import AdAstraCore
import Observation
import SwiftUI

@MainActor @Observable
final class AppModel {
  /// What shows while no page is over it.
  private(set) var base = Screen.opening
  private(set) var path: [Page] = []
  /// What gets focus on the page on screen, when that isn't what had it there before.
  var returnFocus: GalleryFocus?
  private(set) var openingStill: Video?
  private(set) var history = ["opening"]
  private(set) var nextLaunch = NextLaunch()
  private(set) var nextLaunchText: String?
  var alert: AppAlert?
  var launchChoice = LaunchChoice()
  var searchText = ""

  var screen: Screen { path.last?.screen ?? base }

  let services: AppServices
  @ObservationIgnored let early: EarlyVideo

  @ObservationIgnored private var pageCount = 0
  @ObservationIgnored var phase = OpeningPhase.starting
  @ObservationIgnored var viewerActed = false
  @ObservationIgnored var pendingLink: DeepLink?
  @ObservationIgnored var wasInBackground = false
  @ObservationIgnored var leftAt: Date?
  @ObservationIgnored var returning: Task<Void, Never>?
  @ObservationIgnored var actedWhileReturning = false
  @ObservationIgnored var isStarted = false
  @ObservationIgnored var lateWindowIsOpen = true
  @ObservationIgnored var watchers: [Task<Void, Never>] = []
  @ObservationIgnored var launchFiles = LaunchFileRequests()
  @ObservationIgnored var missionFiles = LaunchFileRequests()
  @ObservationIgnored var isTickingNextLaunch = false
  @ObservationIgnored var linkedLaunch: String?
  @ObservationIgnored var shelf = ShelfSignal()
  @ObservationIgnored var openedAt = ContinuousClock.now
  /// What a complete list has dropped since the app opened.
  @ObservationIgnored var removedIDs: Set<String> = []
  var multiview: MultiviewModel?
  /// The pictures as the viewer last arranged them.
  var keptSplit: MultiviewSession?
  /// What was last chosen on each mode page, by whether the page lines up landings.
  @ObservationIgnored var keptChoices: [Bool: (mode: TogetherMode, ids: [String])] = [:]
  @ObservationIgnored private var ticket: Ticket?
  @ObservationIgnored private var stillWatch: StillWatch?
  @ObservationIgnored private let queue: AsyncStream<Queued>.Continuation
  @ObservationIgnored private let featureTypes: [any PlayerFeature.Type]

  init(services: AppServices, featureTypes: [any PlayerFeature.Type] = AppModel.defaultFeatureTypes) {
    self.services = services
    early = EarlyVideo(services: services)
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
    missionFiles.releaseAll(store: services.launches)
    releaseTogether(leaving: [])
    stillWatch?.cancel()
    retirePlayer()
    early.release()
    closeMultiview()
    services.catalog.stop()
  }

  func handle(_ request: AppRequest) {
    noteViewerActed()
    switch request {
    case let .watch(video, options): watch(video, options)
    case let .leavePlayer(alert): leavePlayer(alert)
    case let .gallery(focus): showGallery(on: focus)
    case let .multiview(start): showMultiview(start)
    case let .countdown(launchID): show(.countdown(launchID: launchID))
    case .settings: show(.settings)
    case .search: show(.search)
    case .allVideos: show(.allVideos)
    case .launchTogether, .landTogether, .launchTogetherWith, .landTogetherWith: handleTogether(request)
    }
  }

  func adopt(nextLaunch next: NextLaunch, text: String?) {
    if next != nextLaunch { nextLaunch = next }
    if text != nextLaunchText { nextLaunchText = text }
  }

  func dismissAlert() {
    alert = nil
  }

  /// Opens a page over the one on screen, or goes back to what lies under every page. A video or pictures make way.
  func show(_ next: Screen) { show(next, over: pathUnderVideo) }

  func show(_ next: Screen, over pages: [Page]) {
    retirePlayer()
    guard !next.isBase else { return setPath([], base: next) }
    setPath(pages + [page(next)])
  }

  func showGallery(on focus: GalleryFocus?) {
    show(.gallery)
    returnFocus = focus
  }

  /// What opens inside a video or pictures keeps what Back from them leads to.
  func page(_ screen: Screen, keepsPlace: Bool? = nil) -> Page {
    pageCount += 1
    return Page(number: pageCount, screen: screen, keepsPlace: keepsPlace ?? keptPlace)
  }

  func open(_ video: Video, options: WatchOptions, over pages: [Page], showsStill: Bool, keepsPlace: Bool? = nil) {
    retirePlayer()
    let place = options.startAt ?? services.savedPlaces.place(for: video.id) ?? 0
    let model = makePlayerModel(
      video, player: early.take(video, at: place) ?? services.makePlayer(), options: options, lender: nil, session: PlaybackSession()
    )
    setPath(pages + [page(.player(model), keepsPlace: keepsPlace)])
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

  /// The only place where pages change.
  func setPath(_ next: [Page], base newBase: Screen? = nil) {
    clearStill()
    alert = nil
    returnFocus = nil
    if next.isEmpty { launchChoice = LaunchChoice() }
    if !next.contains(where: \.screen.isSearch) { searchText = "" }
    if !next.contains(where: \.screen.isMultiview) { closeMultiview() }
    releaseTogether(leaving: next)
    withTransaction(Self.atOnce) {
      if let newBase { base = newBase } else if !isOverGallery { base = .gallery }
      path = next
    }
    keepMissionFile()
    early.show(missionVideo.map(services.listed))
    history.append(screen.name)
    DebugLog.write("screen shown: \(screen.name)")
  }

  private var isOverGallery: Bool {
    if case .gallery = base { true } else { false }
  }

  /// Pages change with no transition.
  private static var atOnce: Transaction {
    var transaction = Transaction(animation: nil)
    transaction.disablesAnimations = true
    return transaction
  }

  func retirePlayer() {
    ticket = nil
    if case let .player(model) = screen { model.close() }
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
    guard let model, case let .player(current) = screen, current === model else { return }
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
