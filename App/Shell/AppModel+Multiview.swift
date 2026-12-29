import AdAstraCore
import SwiftUI

extension AppModel {
  func showMultiview(_ start: MultiviewStart, over pages: [Page]? = nil, keepsPlace: Bool? = nil) {
    let live = services.catalog.state.catalog.map { OpeningRules.liveVideos(in: $0, now: services.time.now) } ?? []
    let session =
      switch start {
      case let .live(id): MultiviewSession(live: live, soundOn: id)
      case let .with(video): keptSession(for: video, live: live) ?? MultiviewSession(live: live, first: video)
      case let .together(videos, _): chosenSession(videos)
      }
    present(session, as: start, over: pages ?? pathUnderVideo, keepsPlace: keepsPlace)
  }

  /// Opens the two videos, and Launch Together on them as soon as both can start together.
  func showTogether(_ first: Video, _ second: Video) {
    let together = TogetherModel(choosing: [first.id, second.id])
    together.hasStarted = true
    present(chosenSession([first, second]), as: .with(first), over: [page(.launchTogether(together), keepsPlace: false)], linked: true)
    multiview?.turnOnTogetherWhenReady()
  }

  /// The chosen videos and no live one, the first with the sound.
  func chosenSession(_ videos: [Video]) -> MultiviewSession {
    var session = MultiviewSession(live: [], first: videos[0])
    for video in videos.dropFirst() { session.add(video) }
    return session
  }

  func present(_ session: MultiviewSession, as start: MultiviewStart, over pages: [Page], linked: Bool = false, keepsPlace: Bool? = nil) {
    var fromPlayer = false
    if !linked, case let .player(model) = screen { fromPlayer = !model.fromMultiview }
    let reached = positionReached(by: start, linked: linked)
    retirePlayer()
    closeMultiview()
    guard !session.videos.isEmpty else { return goBack(to: pages, on: nil) }
    let model = MultiviewModel(services: services, session: session) { [weak self] in self?.splitEnded() }
    model.onWatch = { [weak self] in self?.handle(.watch($0, WatchOptions())) }
    model.cameFromPlayer = fromPlayer
    if case let .with(video) = start { model.openedWith = video.id }
    if case .together = start { model.holdsStart = true }
    multiview = model
    setPath(pages + [page(.multiview(start), keepsPlace: linked ? false : keepsPlace)])
    model.start()
    if let reached, case let .with(video) = start { model.tile(video.id)?.continueAt(reached) }
  }

  /// Where the player of the opening video has reached, which a saved place may not hold: it keeps none under a minute.
  private func positionReached(by start: MultiviewStart, linked: Bool) -> Double? {
    guard !linked, case let .with(video) = start, !video.isLive, case let .player(model) = screen,
          !model.fromMultiview, model.video.id == video.id, model.player.position > 0
    else { return nil }
    return model.player.position
  }

  func openTile(_ id: String) {
    noteViewerActed()
    guard case .multiview = screen, let multiview, let tile = multiview.enterFullScreen(id) else { return }
    let model = makePlayerModel(
      tile.video, player: tile.player,
      options: WatchOptions(showsOffer: false, savesPlace: !multiview.together.isOn, address: tile.playback.address),
      lender: multiview, session: nil
    )
    setPath(path + [page(.player(model))])
  }

  func exitPressedOnSplit() {
    if case .player = screen { return handle(.leavePlayer(alert: nil)) }
    noteViewerActed()
    if let multiview {
      if multiview.closeControlsOnBack() || leaveMode() { return }
      if let back = multiview.returnToPlayer() {
        return open(back.video, options: back.options, over: pathUnderVideo, showsStill: false)
      }
    }
    leaveSplit()
  }

  func returnToMultiview() {
    guard let multiview else { return showGallery(on: .firstStill) }
    retirePlayer()
    setPath(pathToSplit)
    if multiview.isUnderPlayer { multiview.comeBack(resumes: !wasInBackground) } else { multiview.exitFullScreen() }
  }

  private var pathToSplit: [Page] {
    if case .player = screen { path.dropLast() } else { path }
  }

  /// The viewer's own arrangement, with what is left of it.
  func arrangement(live: [Video]) -> MultiviewSession? {
    services.catalog.state.catalog.flatMap { keptSplit?.restored(live: live, in: $0) }
  }

  func topLine(live: [Video], nextLaunch: TopLineContent.First?, hasVideos: Bool) -> TopLineContent {
    let arranged = arrangement(live: live).map { Set($0.videos.map(\.id)) }
    let opened = Set(MultiviewSession(live: live).videos.map(\.id))
    return GalleryRules.topLine(
      live: live, nextLaunch: nextLaunch, hasVideos: hasVideos,
      hasArrangement: arranged.map { $0 != opened } ?? false
    )
  }

  /// From the player or the video's page, only an arrangement that holds the video.
  private func keptSession(for video: Video, live: [Video]) -> MultiviewSession? {
    guard var kept = arrangement(live: live) else { return nil }
    switch screen {
    case .player, .mission: break
    default: return kept
    }
    guard kept.index(of: video.id) != nil else { return nil }
    kept.hear(video.id)
    return kept
  }

  /// Pictures nobody added, removed, or moved are not an arrangement. Launch Together's page keeps its own choices.
  private func keepArrangement(of split: MultiviewModel) {
    guard !startedOnPage, split.session.videos.map(\.id) != split.openedIDs else { return }
    keptSplit = split.session
  }

  func closeMultiview() {
    if let multiview { keepArrangement(of: multiview) }
    multiview?.close()
    multiview = nil
  }

  func resumeHeldMultiview() -> Bool {
    guard let multiview else { return false }
    if case let .ready(catalog, _) = services.catalog.state,
       !multiview.hasLive(in: catalog, now: services.time.now) { return false }
    multiview.resume()
    return true
  }

  /// A watch request while a split exists: the video is one of its pictures, or joins them when it is live and there
  /// is room, or plays full screen with the split kept under it.
  func watch(_ video: Video, _ options: WatchOptions) {
    guard let split = multiview else {
      return open(video, options: options, over: pathUnder(video), showsStill: false)
    }
    let isPicture = split.tile(video.id) != nil
    let joins = video.isLive && split.tiles.count < TileLayout.maxPictures && !split.together.isOn && !split.holdsStart
    if !isPicture, !joins {
      return openOverSplit(video, options: options, showsStill: false)
    }
    if case .multiview = screen {} else { returnToMultiview() }
    guard multiview === split else { return open(video, options: options, over: pathUnderVideo, showsStill: false) }
    if !isPicture { return split.join(video) }
    openTile(video.id)
    if case .multiview = screen { split.requestFocus(.tile(video.id)) }
  }

  /// Plays a video full screen, with the pictures kept under it for Back.
  func openOverSplit(_ video: Video, options: WatchOptions, showsStill: Bool) {
    if multiview?.fullScreenID != nil {
      retirePlayer()
      multiview?.exitFullScreen()
    }
    guard let multiview else { return open(video, options: options, over: pathUnderVideo, showsStill: showsStill) }
    multiview.keepUnderPlayer()
    var kept = options
    kept.isOverSplit = true
    open(video, options: kept, over: pathToSplit, showsStill: showsStill)
  }
}
