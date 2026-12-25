import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import SwiftUI
import UIKit
import XCTest

@MainActor
final class ProbeFeature: PlayerFeature {
  static var offer = PlayerChrome()
  static var instances: [ProbeFeature] = []
  static var onBarHidden: (() -> Void)?

  static func reset() {
    offer = PlayerChrome()
    onBarHidden = nil
    instances = []
    SecondProbe.offer = PlayerChrome()
    SecondProbe.instances = []
  }

  let context: any PlayerContext
  private(set) var signals: [PlayerSignal] = []
  private(set) var isClosed = false

  var chrome: PlayerChrome { Self.offer }

  init(context: any PlayerContext) {
    self.context = context
    Self.instances.append(self)
  }

  func handle(_ signal: PlayerSignal) {
    signals.append(signal)
    if case .actionsDismissed = signal { Self.offer.contextualActions = [] }
    if case .transportBar(visible: false) = signal { Self.onBarHidden?() }
  }

  func close() {
    isClosed = true
  }

  func count(_ matches: (PlayerSignal) -> Bool) -> Int {
    signals.filter(matches).count
  }
}

@MainActor
final class SecondProbe: PlayerFeature {
  static var offer = PlayerChrome()
  static var instances: [SecondProbe] = []

  let context: any PlayerContext
  private(set) var signals: [PlayerSignal] = []

  var chrome: PlayerChrome { Self.offer }

  init(context: any PlayerContext) {
    self.context = context
    Self.instances.append(self)
  }

  func handle(_ signal: PlayerSignal) {
    signals.append(signal)
  }

  func close() {}
}

@MainActor
final class FakeSurface: PlayerSurface {
  struct Assignments: Equatable {
    var contextual = 0, info = 0, tabs = 0, menu = 0, skips = 0
  }

  private(set) var assignments = Assignments()
  private(set) var panelCloses: [Bool] = []
  private(set) var contextualAnimated: [Bool] = []
  var isInfoPanelOpen = false

  var contextualActions: [UIAction] = [] {
    didSet {
      assignments.contextual += 1
      contextualAnimated.append(UIView.areAnimationsEnabled)
    }
  }

  var infoViewActions: [UIAction]! = [] { didSet { assignments.info += 1 } }
  var customInfoViewControllers: [UIViewController] = [] { didSet { assignments.tabs += 1 } }
  var transportBarCustomMenuItems: [UIMenuElement] = [] { didSet { assignments.menu += 1 } }
  var ownsSkips = false { didSet { assignments.skips += 1 } }

  func closeInfoPanel(animated: Bool) {
    panelCloses.append(animated)
  }
}

@MainActor
final class RequestLog {
  private(set) var requests: [AppRequest] = []

  var leaves: Int {
    requests.filter { if case .leavePlayer = $0 { true } else { false } }.count
  }

  func record(_ request: AppRequest) {
    requests.append(request)
  }
}

@MainActor
final class AddressLog {
  private(set) var addresses: [URL] = []

  func record(_ url: URL) {
    addresses.append(url)
  }
}

@MainActor
final class RecordingLender: PlayerLender {
  private(set) var swaps: [(old: any PlayerControlling, new: any PlayerControlling)] = []

  func playerSwapped(from old: any PlayerControlling, to new: any PlayerControlling) {
    swaps.append((old, new))
  }
}

@MainActor
struct PlayerFixture {
  let model: PlayerModel
  let player: FakePlayer
  let surface: FakeSurface
  let services: AppServices
  let time: ManualTime
  let requests: RequestLog
  let places: SavedPlaces
  let preferences: Preferences

  static func make(
    video: Video = .recorded,
    options: WatchOptions = WatchOptions(),
    lender: (any PlayerLender)? = nil,
    session: PlaybackSession? = nil,
    player: FakePlayer = FakePlayer(),
    featureTypes: [any PlayerFeature.Type] = [ProbeFeature.self],
    loadArtwork: @escaping @MainActor (URL) async -> Data? = { _ in nil },
    test: XCTestCase
  ) throws -> PlayerFixture {
    let suite = "PlayerModelTests.\(UUID().uuidString)"
    test.addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: suite) }
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    let time = ManualTime()
    let corrected = CorrectedTime(base: time)
    let reachability = StubReachability()
    let fetcher = StubFetcher()
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let places = SavedPlaces(defaults: defaults)
    let preferences = Preferences(defaults: defaults)
    let location = try CatalogLocation(address: nil)
    let catalog = CatalogStore(
      location: location, isDebug: true, fetcher: fetcher, time: corrected,
      reachability: reachability, folder: folder
    )
    let services = AppServices(
      time: corrected, fetcher: fetcher, reachability: reachability, makePlayer: { FakePlayer() },
      catalog: catalog, savedPlaces: places, preferences: preferences,
      launches: LaunchStore(location: location, fetcher: fetcher, time: corrected)
    )
    let log = RequestLog()
    let model = PlayerModel(
      video: video, player: player, services: services, options: options, lender: lender,
      session: session, featureTypes: featureTypes, loadArtwork: loadArtwork, request: { log.record($0) }
    )
    let surface = FakeSurface()
    ProbeFeature.reset()
    test.addTeardownBlock { @MainActor in
      model.close()
      ProbeFeature.reset()
    }
    return PlayerFixture(
      model: model, player: player, surface: surface, services: services, time: time, requests: log,
      places: places, preferences: preferences
    )
  }

  func startAndAttach() {
    model.start()
    model.attach(surface)
  }

  func tick(_ seconds: Int = 1) async {
    for _ in 0 ..< seconds {
      _ = await waitUntil { time.pendingSleepers > 0 }
      await time.advance(by: 1)
    }
    await Task.yield()
  }

  var feature: ProbeFeature { ProbeFeature.instances[0] }
}

extension Video {
  static let recorded = Video(
    id: "recorded", kind: .postedVideo, title: "A recording", description: "About the recording.",
    date: Date(timeIntervalSince1970: 1_800_000_000),
    streamURL: URL(string: "https://video.twimg.com/recorded.m3u8"), durationSeconds: 600
  )

  static let live = Video(
    id: "live", kind: .broadcast, title: "On now", description: "About the broadcast.",
    date: Date(timeIntervalSince1970: 1_800_000_000), state: .live,
    streamURL: URL(string: "https://video.twimg.com/live.m3u8")
  )
}

@MainActor
extension XCTestCase {
  func action(_ title: String) -> UIAction {
    UIAction(title: title, identifier: UIAction.Identifier(title)) { _ in }
  }
}
