import AdAstraCore
import Observation
import SwiftUI

@MainActor @Observable
final class AppModel {
  private(set) var screen = Screen.opening
  private(set) var openingStill: Video?
  private(set) var history = ["opening"]
  var alert: AppAlert?

  let services: AppServices

  @ObservationIgnored var phase = OpeningPhase.starting
  @ObservationIgnored var viewerActed = false
  @ObservationIgnored var pendingLink: DeepLink?
  @ObservationIgnored var wasInBackground = false
  @ObservationIgnored var returning: Task<Void, Never>?
  @ObservationIgnored var actedWhileReturning = false
  @ObservationIgnored var isStarted = false
  @ObservationIgnored var watchers: [Task<Void, Never>] = []
  @ObservationIgnored var openedAt = ContinuousClock.now
  @ObservationIgnored private var ticket: Ticket?
  @ObservationIgnored private var stillWatcher: Task<Void, Never>?
  @ObservationIgnored private let queue: AsyncStream<Queued>.Continuation

  init(services: AppServices) {
    self.services = services
    let (stream, continuation) = AsyncStream.makeStream(of: Queued.self)
    queue = continuation
    Task { [weak self] in
      for await item in stream { self?.carryOut(item) }
    }
  }

  deinit {
    queue.finish()
  }

  static func makeLive() -> AppModel? {
    do {
      return try AppModel(services: AppServices.live())
    } catch {
      DebugLog.write("services unavailable: \(error)")
      return nil
    }
  }

  func stop() {
    returning?.cancel()
    for watcher in watchers { watcher.cancel() }
    watchers = []
    stillWatcher?.cancel()
    retirePlayer()
    services.catalog.stop()
  }

  func handle(_ request: AppRequest) {
    viewerActed = true
    if returning != nil { actedWhileReturning = true }
    switch request {
    case let .watch(video, options): open(video, options: options, origin: origin(), showsStill: false)
    case let .leavePlayer(alert): leavePlayer(alert)
    case let .gallery(focus): show(.gallery(focus: focus))
    case let .multiview(start): showMultiview(start, showsStill: false)
    case let .countdown(launchID): show(.countdown(launchID: launchID))
    case .settings: show(.settings)
    case .allVideos: show(.allVideos)
    }
  }

  func dismissAlert() {
    alert = nil
  }

  func show(_ next: Screen) {
    retirePlayer()
    setScreen(next)
  }

  func open(_ video: Video, options: WatchOptions, origin: Origin, showsStill: Bool) {
    retirePlayer()
    let ticket = Ticket()
    self.ticket = ticket
    let model = PlayerModel(
      video: video, player: services.makePlayer(), services: services, options: options,
      session: PlaybackSession(), featureTypes: Self.featureTypes,
      request: { [queue] request in queue.yield(Queued(request: request, ticket: ticket)) }
    )
    setScreen(.player(model, origin: origin))
    if showsStill { showStill(over: model) }
  }

  func showMultiview(_ start: MultiviewStart, showsStill: Bool) {
    let live = services.catalog.state.catalog.map { OpeningRules.liveVideos(in: $0, now: services.time.now) } ?? []
    let video: Video? =
      switch start {
      case let .with(video): video
      case let .live(id): live.first { $0.id == id } ?? live.first
      }
    guard let video else { return show(.gallery(focus: nil)) }
    open(video, options: WatchOptions(), origin: .gallery, showsStill: showsStill)
  }

  private func leavePlayer(_ alert: AppAlert?) {
    guard case let .player(model, origin) = screen else { return }
    switch origin {
    case .gallery: show(.gallery(focus: .video(model.video.id)))
    case .allVideos: show(.allVideos)
    case .multiview: show(.multiview(.live(soundOn: nil)))
    }
    self.alert = alert
  }

  private func origin() -> Origin {
    switch screen {
    case let .player(_, origin): origin
    case .allVideos: .allVideos
    case .multiview: .multiview
    default: .gallery
    }
  }

  func setScreen(_ next: Screen) {
    clearStill()
    screen = next
    history.append(next.name)
    DebugLog.write("screen shown: \(next.name)")
  }

  private func retirePlayer() {
    ticket = nil
    if case let .player(model, _) = screen { model.close() }
  }

  private func carryOut(_ item: Queued) {
    guard item.ticket === ticket else { return }
    handle(item.request)
  }

  private func showStill(over model: PlayerModel) {
    openingStill = model.video
    let events = model.player.events()
    let started = ContinuousClock.now
    stillWatcher = Task { [weak self, weak model] in
      for await event in events {
        switch event {
        case .firstFrame:
          self?.logFirstFrame(since: started)
          self?.clearStill(of: model)
          return
        case .failed, .ended:
          self?.clearStill(of: model)
          return
        default:
          break
        }
      }
    }
    model.start()
  }

  private func clearStill(of model: PlayerModel?) {
    guard let model, case let .player(current, _) = screen, current === model else { return }
    openingStill = nil
  }

  private func clearStill() {
    stillWatcher?.cancel()
    stillWatcher = nil
    openingStill = nil
  }

  private func logFirstFrame(since started: ContinuousClock.Instant) {
    DebugLog.write(
      String(
        format: "time to first frame: %.2f s after the opening still, %.2f s after the app opened",
        Self.seconds(since: started), Self.seconds(since: openedAt)
      )
    )
  }

  private static func seconds(since instant: ContinuousClock.Instant) -> Double {
    let parts = (ContinuousClock.now - instant).components
    return Double(parts.seconds) + Double(parts.attoseconds) / 1e18
  }

  private static var featureTypes: [any PlayerFeature.Type] {
    var types = PlayerFeatures.all
    #if DEBUG
    if TestCover.isRequested { types.append(TestCover.self) }
    if TestActions.isRequested { types.append(TestActions.self) }
    #endif
    return types
  }

  private struct Queued: Sendable {
    let request: AppRequest
    let ticket: Ticket
  }

  private final class Ticket: Sendable {}
}
