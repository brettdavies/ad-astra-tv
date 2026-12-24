import AdAstraCore
import Observation
import SwiftUI

@MainActor @Observable
final class AppModel {
  private(set) var screen = Screen.opening
  private(set) var openingStill: Video?
  private(set) var history = ["opening"]
  private(set) var nextLaunch = NextLaunch()
  private(set) var nextLaunchText: String?
  var alert: AppAlert?
  var launchChoice = LaunchChoice()

  let services: AppServices

  @ObservationIgnored var phase = OpeningPhase.starting
  @ObservationIgnored var viewerActed = false
  @ObservationIgnored var pendingLink: DeepLink?
  @ObservationIgnored var wasInBackground = false
  @ObservationIgnored var returning: Task<Void, Never>?
  @ObservationIgnored var actedWhileReturning = false
  @ObservationIgnored var isStarted = false
  @ObservationIgnored var lateWindowIsOpen = true
  @ObservationIgnored var watchers: [Task<Void, Never>] = []
  @ObservationIgnored var launchFiles = LaunchFileRequests()
  @ObservationIgnored var isTickingNextLaunch = false
  @ObservationIgnored var linkedLaunch: String?
  @ObservationIgnored var shelf = ShelfSignal()
  @ObservationIgnored var openedAt = ContinuousClock.now
  var multiview: MultiviewModel?
  @ObservationIgnored var together: TogetherModel?
  @ObservationIgnored private var ticket: Ticket?
  @ObservationIgnored private var stillWatch: StillWatch?
  @ObservationIgnored private let queue: AsyncStream<Queued>.Continuation
  @ObservationIgnored private let featureTypes: [any PlayerFeature.Type]

  init(services: AppServices, featureTypes: [any PlayerFeature.Type] = AppModel.defaultFeatureTypes) {
    self.services = services
    self.featureTypes = featureTypes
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
    releaseLaunchFiles()
    releaseTogether()
    stillWatch?.cancel()
    retirePlayer()
    closeMultiview()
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
    case .allVideos: show(.allVideos(focus: nil))
    case .launchTogether: show(.launchTogether)
    case let .launchTogetherWith(video): openTogetherPage(with: video)
    }
  }

  func adopt(nextLaunch next: NextLaunch, text: String?) {
    if next != nextLaunch { nextLaunch = next }
    if text != nextLaunchText { nextLaunchText = text }
  }

  func dismissAlert() {
    alert = nil
  }

  func show(_ next: Screen) {
    retirePlayer()
    keepMultiview(for: next)
    setScreen(next)
  }

  func open(_ video: Video, options: WatchOptions, origin: Origin, showsStill: Bool) {
    retirePlayer()
    closeMultiview()
    let model = makePlayerModel(
      video, player: services.makePlayer(), options: options, lender: nil, session: PlaybackSession()
    )
    setScreen(.player(model, origin: origin))
    if showsStill { showStill(over: model) }
  }

  func makePlayerModel(
    _ video: Video, player: any PlayerControlling, options: WatchOptions,
    lender: (any PlayerLender)?, session: PlaybackSession?
  ) -> PlayerModel {
    let ticket = Ticket()
    self.ticket = ticket
    return PlayerModel(
      video: video, player: player, services: services, options: options, lender: lender,
      session: session, featureTypes: featureTypes,
      request: { [queue] request in queue.yield(Queued(request: request, ticket: ticket)) }
    )
  }

  private func leavePlayer(_ alert: AppAlert?) {
    guard case let .player(model, origin) = screen else { return }
    switch origin {
    case .gallery: show(.gallery(focus: .video(model.video.id)))
    case .allVideos: show(.allVideos(focus: model.video.id))
    case .multiview: return returnToMultiview()
    }
    self.alert = alert
  }

  private func origin() -> Origin {
    switch screen {
    case let .player(_, origin): origin == .multiview ? .gallery : origin
    case .allVideos: .allVideos
    default: .gallery
    }
  }

  func setScreen(_ next: Screen) {
    clearStill()
    if case .gallery = next { launchChoice = LaunchChoice() }
    keepTogether(for: next)
    screen = next
    history.append(next.name)
    DebugLog.write("screen shown: \(next.name)")
  }

  func retirePlayer() {
    ticket = nil
    if case let .player(model, _) = screen { model.close() }
  }

  private func carryOut(_ item: Queued) {
    guard item.ticket === ticket else { return }
    handle(item.request)
  }

  private func showStill(over model: PlayerModel) {
    openingStill = model.video
    let started = ContinuousClock.now
    let watch = StillWatch(model: model) { [weak self, weak model] ending in
      if ending == .firstFrame { self?.logFirstFrame(since: started) }
      self?.clearStill(of: model)
    }
    stillWatch = watch
    watch.start()
    model.start()
  }

  private func clearStill(of model: PlayerModel?) {
    guard let model, case let .player(current, _) = screen, current === model else { return }
    clearStill()
  }

  private func clearStill() {
    stillWatch?.cancel()
    stillWatch = nil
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

  static var defaultFeatureTypes: [any PlayerFeature.Type] {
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
