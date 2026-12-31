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
  private(set) var hidesBar = false
  private(set) var leaveRequests = 0

  var isLent: Bool { lender != nil }
  var isPanelOpen: Bool { surfaceWriter.isPanelOpen }
  var fromMultiview: Bool { isLent || options.isOverSplit }
  var playerHandlesBack: Bool { transportBarVisible && cover == nil }
  var playPauseSituation: VideoSituation { VideoSituation(isCovered: cover != nil, isLive: video.isLive) }
  #if DEBUG
  var contextualActionCount: Int { surfaceWriter.contextualActionCount }
  #endif

  @ObservationIgnored private let lender: (any PlayerLender)?
  @ObservationIgnored let session: PlaybackSession?
  @ObservationIgnored private let featureTypes: [any PlayerFeature.Type]
  @ObservationIgnored private let onRequest: @MainActor (AppRequest) -> Void
  @ObservationIgnored let keeper: PlaceKeeper
  @ObservationIgnored let loadArtwork: @MainActor (URL) async -> Data?
  @ObservationIgnored var artwork: Data?
  @ObservationIgnored private var features: [any PlayerFeature] = []
  @ObservationIgnored private let surfaceWriter: PlayerSurfaceWriter
  @ObservationIgnored var tasks = Tasks()
  @ObservationIgnored private var isStarted = false
  @ObservationIgnored private(set) var isClosed = false
  @ObservationIgnored private var wasInBackground = false
  @ObservationIgnored private var reportedBar = false
  @ObservationIgnored private var reportedCovered = false
  @ObservationIgnored private var holdsInfoBack: Bool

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
    surfaceWriter = PlayerSurfaceWriter(isLive: video.isLive)
    let placeKeeper = PlaceKeeper(places: services.savedPlaces, videoID: video.id)
    if !options.savesPlace || options.startsShortVersion { placeKeeper.setPolicy(.never) }
    keeper = placeKeeper
    let holds = MomentsTab.mayHaveMoments(video)
    holdsInfoBack = holds
    metadata = PlayerMetadata(video: video, subtitle: nil, holdsBack: holds)
  }

  func start() {
    guard !isStarted, !isClosed else { return }
    isStarted = true
    features = featureTypes.map { $0.init(context: self) }
    feature(MomentsTab.self)?.closePanel = { [weak self] in self?.surfaceWriter.closePanel() }
    watchPlayer()
    watchCatalog()
    runTicks()
    fetchArtwork()
    if lender == nil { begin() }
    refresh()
    DebugLog.write("player model started \(video.id)")
  }

  func attach(_ surface: any PlayerSurface) {
    surfaceWriter.attach(surface)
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
    surfaceWriter.detach()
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
    // The system hides the bar. A press that misses it is used up.
    if playerHandlesBack { return }
    if !closeOffer(), !isBackHeld { request(.leavePlayer(alert: nil)) }
  }

  private var isBackHeld: Bool {
    let now = services.time.now
    return features.contains { $0.chrome.backHold?.isHeld(at: now) == true }
  }

  @discardableResult
  func closeOffer() -> Bool {
    guard cover == nil, surfaceWriter.hasContextualActions else { return false }
    surfaceWriter.clearContextualActions()
    send(.actionsDismissed)
    return true
  }

  func backSeen() {
    // A menu in the bar is presented as the panel is, and Back closes only the menu.
    if transportBarVisible, !isPanelOpen { send(.backHidesBar) }
  }

  func transportBar(visible: Bool) {
    DebugLog.write("bar callback visible=\(visible) cover=\(cover != nil) flag=\(transportBarVisible)")
    reportedBar = visible
    updateBar()
  }

  private func updateBar() {
    let shown = reportedBar && cover == nil && !hidesBar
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
      // AVKit plays the video again as the app comes back.
      if lender == nil, !video.isLive { player.pause() }
      send(.foreground)
    default:
      break
    }
  }

  private func saveNow() {
    keeper.saveNow(position: player.position, duration: player.duration)
  }

  func send(_ signal: PlayerSignal) {
    guard !isClosed else { return }
    for feature in features { feature.handle(signal) }
    refresh()
  }
}

extension PlayerModel {
  func refresh() {
    let merged = MergedChrome(features.map(\.chrome), isLive: video.isLive)
    surfaceWriter.apply(merged) { [weak self] in self?.refresh() }
    releaseHeldMetadata()
    let next = PlayerMetadata(
      video: video, subtitle: merged.chrome.subtitle, behind: merged.chrome.behind, artwork: artwork,
      holdsBack: holdsInfoBack
    )
    if next != metadata { metadata = next }
    hideBar(merged.chrome.hidesBar && !surfaceWriter.isPanelOpen)
    showViews(merged.chrome)
    reportCovered(by: merged.chrome)
  }

  /// A one-way latch: once the player has had either part, AVKit keeps Info for the viewing, so withdrawing them later would
  /// leave it empty. An open panel changes nothing, so a release waits until it closes.
  private func releaseHeldMetadata() {
    guard holdsInfoBack, isStarted, !surfaceWriter.isPanelOpen else { return }
    if feature(MomentsTab.self)?.mayOffer != true { holdsInfoBack = false }
  }

  /// An offer or a cover is what Back removes before it leaves the picture.
  private func reportCovered(by chrome: PlayerChrome) {
    let covered = !chrome.contextualActions.isEmpty || chrome.cover != nil
    guard covered != reportedCovered else { return }
    reportedCovered = covered
    send(.covered(covered))
  }

  private func hideBar(_ hides: Bool) {
    guard hides != hidesBar else { return }
    hidesBar = hides
    // AVKit sends no callback for a bar that goes with its controls, and does not bring that bar back.
    if hides { reportedBar = false }
    updateBar()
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
}
