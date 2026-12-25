import AdAstraCore
import Observation
import SwiftUI

@MainActor protocol PlayerLender: AnyObject {
  func playerSwapped(from old: any PlayerControlling, to new: any PlayerControlling)
}

@MainActor @Observable
final class PlayerModel: PlayerContext {
  let video: Video
  let services: AppServices
  let options: WatchOptions
  private(set) var player: any PlayerControlling
  private(set) var metadata: PlayerMetadata
  private(set) var overlay: AnyView?
  private(set) var cover: AnyView?
  private(set) var transportBarVisible = false
  private(set) var leaveRequests = 0

  var isLent: Bool { lender != nil }
  var fromMultiview: Bool { isLent || options.isOverSplit }
  var playerHandlesBack: Bool { transportBarVisible && cover == nil }
  var handlesPlayPause: Bool { video.isLive && cover == nil }
  #if DEBUG
  var contextualActionCount: Int { applied.contextual.count }
  #endif

  @ObservationIgnored private let lender: (any PlayerLender)?
  @ObservationIgnored private let session: PlaybackSession?
  @ObservationIgnored private let featureTypes: [any PlayerFeature.Type]
  @ObservationIgnored private let onRequest: @MainActor (AppRequest) -> Void
  @ObservationIgnored private let keeper: PlaceKeeper
  @ObservationIgnored private let loadArtwork: @MainActor (URL) async -> Data?
  @ObservationIgnored private var artwork: Data?
  @ObservationIgnored private var features: [any PlayerFeature] = []
  @ObservationIgnored private weak var surface: (any PlayerSurface)?
  @ObservationIgnored private var applied = AppliedChrome()
  @ObservationIgnored private var infoHandlers: [InfoAction: @MainActor () -> Void] = [:]
  @ObservationIgnored private var tasks = Tasks()
  @ObservationIgnored private var isStarted = false
  @ObservationIgnored private var isClosed = false
  @ObservationIgnored private var wasInBackground = false
  @ObservationIgnored private var reportedBar = false
  @ObservationIgnored private var reportedCovered = false

  init(
    video: Video,
    player: any PlayerControlling,
    services: AppServices,
    options: WatchOptions = WatchOptions(),
    lender: (any PlayerLender)? = nil,
    session: PlaybackSession? = nil,
    featureTypes: [any PlayerFeature.Type] = PlayerFeatures.all,
    loadArtwork: @escaping @MainActor (URL) async -> Data? = { await PlayerArtwork.data(at: $0) },
    request: @escaping @MainActor (AppRequest) -> Void
  ) {
    self.video = video
    self.player = player
    self.services = services
    self.options = options
    self.lender = lender
    self.session = session
    self.featureTypes = featureTypes
    self.loadArtwork = loadArtwork
    onRequest = request
    let placeKeeper = PlaceKeeper(places: services.savedPlaces, videoID: video.id)
    if !options.savesPlace { placeKeeper.setPolicy(.never) }
    keeper = placeKeeper
    metadata = PlayerMetadata(
      video: video, subtitle: nil, showsExplanation: services.preferences.videoDescriptions
    )
  }

  func start() {
    guard !isStarted, !isClosed else { return }
    isStarted = true
    features = featureTypes.map { $0.init(context: self) }
    watchPlayer()
    watchCatalog()
    runTicks()
    fetchArtwork()
    if lender == nil { begin() }
    refresh()
    DebugLog.write("player model started \(video.id)")
  }

  func attach(_ surface: any PlayerSurface) {
    self.surface = surface
    applied = AppliedChrome()
    refresh()
  }

  func close() {
    guard !isClosed else { return }
    isClosed = true
    saveNow()
    for feature in features.reversed() { feature.close() }
    features = []
    tasks.cancelAll()
    session?.stop()
    if lender == nil { player.close() }
    surface = nil
    DebugLog.write("player model closed \(video.id)")
  }

  func makePlayer() -> any PlayerControlling { services.makePlayer() }

  func swapPlayer(to new: any PlayerControlling) {
    guard !isClosed else {
      new.close()
      return
    }
    let old = player
    player = new
    watchPlayer()
    if let lender { lender.playerSwapped(from: old, to: new) } else { old.close() }
  }

  func request(_ request: AppRequest) {
    if case .leavePlayer = request { leaveRequests += 1 }
    onRequest(request)
  }

  func setPlacePolicy(_ policy: PlacePolicy) {
    guard options.savesPlace else { return }
    keeper.setPolicy(policy)
  }

  func holdPlaceSaves(_ held: Bool) {
    keeper.isHeld = held
  }

  func backPressed() {
    guard cover != nil || applied.contextual.isEmpty else {
      applied.contextual = []
      UIView.performWithoutAnimation { surface?.contextualActions = [] }
      send(.actionsDismissed)
      return
    }
    request(.leavePlayer(alert: nil))
  }

  func transportBar(visible: Bool) {
    DebugLog.write("bar callback visible=\(visible) cover=\(cover != nil) flag=\(transportBarVisible)")
    reportedBar = visible
    updateBar()
  }

  private func updateBar() {
    let shown = reportedBar && cover == nil
    guard shown != transportBarVisible else { return }
    transportBarVisible = shown
    send(.transportBar(visible: shown))
  }

  func userMoved(to seconds: Double) {
    guard seconds.isFinite else { return }
    send(.userMoved(to: seconds))
  }

  func skip(forward: Bool) { send(.skip(forward: forward)) }

  func selectPressed() { send(.selectPressed) }

  func feature<F: PlayerFeature>(_ type: F.Type) -> F? { features.lazy.compactMap { $0 as? F }.first }

  func scenePhaseChanged(_ phase: ScenePhase) {
    switch phase {
    case .background:
      saveNow()
      player.pause()
      wasInBackground = true
      send(.background)
    case .active where wasInBackground:
      wasInBackground = false
      send(.foreground)
    default:
      break
    }
  }

  private func begin() {
    guard let url = video.playbackURLs.first else {
      send(.playback(.failed("This video has no stream address.")))
      return
    }
    openSession()
    if options.soundRise > 0 { player.volume = 0 }
    player.load(url, isLive: video.isLive)
    player.play()
  }

  private func openSession() {
    guard let session else { return }
    do { try session.activate() } catch { DebugLog.write("audio session: \(error.localizedDescription)") }
    session.resumeAfterInterruption(
      wantsToPlay: { [weak self] in self?.player.wantsToPlay ?? false },
      resume: { [weak self] in self?.player.play() },
      pause: { [weak self] in
        guard let player = self?.player, player.state != .playing else { return }
        player.pause()
      }
    )
  }

  private func saveNow() {
    keeper.saveNow(position: player.position, duration: player.duration)
  }

  private func watchPlayer() {
    let events = player.events()
    tasks.player?.cancel()
    tasks.player = Task { [weak self] in
      for await event in events { self?.playerEvent(event) }
    }
  }

  private func fetchArtwork() {
    guard let address = PlayerArtwork.address(for: video) else { return }
    tasks.artwork = Task { [weak self, loadArtwork] in
      let data = await loadArtwork(address)
      guard let self, !Task.isCancelled, !isClosed, let data else { return }
      artwork = data
      refresh()
    }
  }

  private func watchCatalog() {
    let events = services.catalog.events()
    tasks.catalog = Task { [weak self] in
      for await event in events { self?.send(.catalog(event)) }
    }
  }

  private func runTicks() {
    tasks.tick = Task { [weak self] in
      while !Task.isCancelled {
        guard let time = self?.services.time else { return }
        do { try await time.sleep(for: 1) } catch { return }
        self?.tick()
      }
    }
  }

  private func tick() {
    if player.state == .playing {
      keeper.tick(elapsed: 1, position: player.position, duration: player.duration)
    }
    send(.tick)
  }

  private func playerEvent(_ event: PlaybackEvent) {
    if event == .firstFrame { raiseSound() }
    send(.playback(event))
  }

  private func raiseSound() {
    guard options.soundRise > 0, tasks.sound == nil else { return }
    let steps = max(1, Int(options.soundRise * 4))
    let interval = options.soundRise / Double(steps)
    tasks.sound = Task { [weak self] in
      for step in 1 ... steps {
        guard let time = self?.services.time else { return }
        do { try await time.sleep(for: interval) } catch { return }
        self?.player.volume = Float(step) / Float(steps)
      }
    }
  }

  private func send(_ signal: PlayerSignal) {
    guard !isClosed else { return }
    for feature in features { feature.handle(signal) }
    refresh()
  }

  private struct Tasks {
    var player: Task<Void, Never>?
    var catalog: Task<Void, Never>?
    var tick: Task<Void, Never>?
    var sound: Task<Void, Never>?
    var artwork: Task<Void, Never>?

    func cancelAll() {
      player?.cancel()
      catalog?.cancel()
      tick?.cancel()
      sound?.cancel()
      artwork?.cancel()
    }
  }
}

extension PlayerModel {
  struct AppliedChrome {
    var contextual: [MergedChrome.ActionKey] = []
    var info: [InfoAction] = []
    var tabs: [ObjectIdentifier] = []
    var menu: [ObjectIdentifier] = []
    var ownsSkips = false
  }

  private func refresh() {
    let merged = MergedChrome(features.map(\.chrome), isLive: video.isLive)
    infoHandlers.merge(merged.chrome.infoActions) { _, new in new }
    applyToSurface(merged)
    let next = PlayerMetadata(
      video: video, subtitle: merged.chrome.subtitle, showsExplanation: services.preferences.videoDescriptions,
      artwork: artwork
    )
    if next != metadata { metadata = next }
    showViews(merged.chrome)
    reportCovered(by: merged.chrome)
  }

  /// An offer or a cover is what Back removes before it leaves the picture.
  private func reportCovered(by chrome: PlayerChrome) {
    let covered = !chrome.contextualActions.isEmpty || chrome.cover != nil
    guard covered != reportedCovered else { return }
    reportedCovered = covered
    send(.covered(covered))
  }

  private func showViews(_ chrome: PlayerChrome) {
    guard overlay != nil || cover != nil || chrome.overlay != nil || chrome.cover != nil else { return }
    let coverAppears = cover == nil && chrome.cover != nil
    if coverAppears || (cover != nil && chrome.cover == nil) {
      DebugLog.write("cover \(coverAppears ? "up" : "gone") bar flag=\(transportBarVisible)")
    }
    overlay = chrome.overlay
    cover = chrome.cover
    updateBar()
  }

  private func applyToSurface(_ merged: MergedChrome) {
    guard let surface else { return }
    if merged.contextualKey != applied.contextual {
      applied.contextual = merged.contextualKey
      surface.contextualActions = merged.chrome.contextualActions.map(contextualAction)
    }
    if merged.infoOrder != applied.info {
      applied.info = merged.infoOrder
      surface.infoViewActions = merged.infoOrder.isEmpty ? nil : merged.infoOrder.map(infoAction)
    }
    if merged.tabsKey != applied.tabs {
      applied.tabs = merged.tabsKey
      surface.customInfoViewControllers = merged.chrome.infoTabs
    }
    if merged.menuKey != applied.menu {
      applied.menu = merged.menuKey
      surface.transportBarCustomMenuItems = merged.chrome.menuItems
    }
    if merged.chrome.ownsSkips != applied.ownsSkips {
      applied.ownsSkips = merged.chrome.ownsSkips
      surface.ownsSkips = merged.chrome.ownsSkips
    }
  }

  private func contextualAction(_ action: UIAction) -> UIAction {
    UIAction(title: action.title, image: action.image, identifier: action.identifier) { [weak self] _ in
      action.performWithSender(nil, target: nil)
      self?.refresh()
    }
  }

  private func infoAction(_ action: InfoAction) -> UIAction {
    UIAction(
      title: InfoActions.title(for: action, isLive: video.isLive),
      identifier: UIAction.Identifier("info.\(action)")
    ) { [weak self] _ in
      guard let self else { return }
      let replacesPlayer = action == .watchLive && !video.isLive
      surface?.closeInfoPanel(animated: !replacesPlayer)
      infoHandlers[action]?()
    }
  }

  func playPausePressed() {
    let pressed = player
    let wasPaused = pressed.state == .paused
    Task { [weak self] in
      try? await self?.services.time.sleep(for: Self.playPauseDelay)
      guard let self, !isClosed, cover == nil, player === pressed, (pressed.state == .paused) == wasPaused else { return }
      if wasPaused { pressed.play() } else { pressed.pause() }
    }
  }

  /// AVKit ignores Play/Pause until about 60 s are seekable; the wait lets it act first on a longer stream, so one press never toggles twice.
  static let playPauseDelay = 0.25
}
