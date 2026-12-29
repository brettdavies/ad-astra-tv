import AdAstraCore

/// What a broadcast that began while the app was away took the place of.
enum LeftOpen {
  struct Pictures {
    let videos: [Video]
    let soundID: String?
    let places: [String: Double]
    let openedFrom: Origin
    let openedWith: String?
    let cameFromPlayer: Bool

    @MainActor init(_ split: MultiviewModel, showing tiles: [TileModel]) {
      videos = tiles.map(\.video)
      soundID = split.soundID
      places = Dictionary(tiles.map { ($0.id, $0.player.position) }, uniquingKeysWith: { first, _ in first })
      openedFrom = split.openedFrom
      openedWith = split.openedWith
      cameFromPlayer = split.cameFromPlayer
    }
  }

  case page(Screen)
  case video(MultiviewModel.PlayerReturn)
  case pictures(Pictures)
}

extension AppModel {
  /// Starts what is live after a return to the app. Back from it leads to what was open.
  func startLive(_ opening: Opening, showsStill: Bool = true) {
    let recordings = recordingsInSplit
    if case let .player(video) = opening, !recordings.isEmpty {
      multiview?.resume()
      return openOverSplit(video, options: WatchOptions(), showsStill: true)
    }
    switch opening {
    case .gallery: break
    case let .player(video):
      let origin = if case .player = screen { originOfWatch(video) } else { keepWhatIsOpen(recordings) }
      open(video, options: WatchOptions(), origin: origin, showsStill: showsStill)
    case let .multiview(videos): showMultiview(.live(soundOn: videos[0].id), from: keepWhatIsOpen(recordings))
    }
  }

  /// The Watch Live of a page, which Back leads to again.
  func watchLive(_ offered: OfferedLive) {
    let live = offered.videos
    guard !live.isEmpty else { return }
    noteViewerActed()
    startLive(live.count == 1 ? .player(live[0]) : .multiview(live), showsStill: false)
  }

  /// A live broadcast chosen inside another video leads back to it. A recording chosen inside that broadcast takes the
  /// first one's place. One that Back already leads to is gone back to, with its own way back.
  func originOfWatch(_ video: Video) -> Origin {
    guard case let .player(model, origin) = screen else { return currentOrigin }
    if origin == .leftOpen {
      let kept = leftOpen.lastIndex { if case let .video(back) = $0 { back.video.id == video.id } else { false } }
      if let at = kept ?? (video.isLive ? nil : leftOpen.indices.last), case let .video(back) = leftOpen[at] {
        leftOpen.removeSubrange(at...)
        return back.origin
      }
    }
    return video.isLive && video.id != model.video.id ? keepWhatIsOpen([]) : currentOrigin
  }

  func reopenWhatWasOpen(on videoID: String?) {
    guard let open = leftOpen.popLast() else { return goBack(to: .gallery, on: videoID) }
    switch open {
    case let .page(screen): show(screen)
    case let .video(back) where back.video.isLive && !isStillLive(back.video): goBack(to: back.origin, on: back.video.id)
    case let .video(back): returnToVideo(back)
    case let .pictures(pictures): reopen(pictures)
    }
  }

  private func isStillLive(_ video: Video) -> Bool {
    services.catalog.state.catalog.map { OpeningRules.isLive(video.id, in: $0, now: services.time.now) } ?? true
  }

  func playerReturn(of model: PlayerModel, to origin: Origin) -> MultiviewModel.PlayerReturn {
    let position = model.video.isLive ? 0 : model.player.position
    return MultiviewModel.PlayerReturn(video: model.video, origin: origin, startAt: position > 0 ? position : nil)
  }

  private var recordingsInSplit: [TileModel] {
    multiview?.tiles.filter { !$0.video.isLive && !$0.playback.isOver } ?? []
  }

  /// The Together page, the countdown and a mission's page are their own way back. So is the page that started the pictures on screen.
  private func keepWhatIsOpen(_ recordings: [TileModel]) -> Origin {
    switch screen {
    case .multiview, .player(_, .multiview):
      guard let split = multiview, split.openedFrom != .launchTogether, !recordings.isEmpty else { return currentOrigin }
      keep(.pictures(LeftOpen.Pictures(split, showing: recordings)))
    case let .player(model, origin): keep(.video(playerReturn(of: model, to: origin)))
    case .gallery, .allVideos, .search, .settings:
      // A page on its way out can still report its focus.
      keep(.page(placeOnPage.flatMap { $0.name == screen.name ? $0 : nil } ?? screen))
    case .countdown, .mission, .launchTogether, .opening, .trouble: return currentOrigin
    }
    return .leftOpen
  }

  /// What is on screen can itself lead back to something kept before it.
  private func keep(_ open: LeftOpen) {
    leftOpen = (currentOrigin == .leftOpen ? leftOpen : []) + [open]
  }

  /// Back from a mode turned on in Multiview: the pictures as they were before it.
  func leaveMode() -> Bool {
    guard let multiview, multiview.together.isOn, let pictures = multiview.beforeMode else { return false }
    noteViewerActed()
    // What the viewer changed during the mode is not the arrangement that closing keeps.
    multiview.session = session(of: pictures)
    reopen(pictures)
    return true
  }

  private func session(of pictures: LeftOpen.Pictures) -> MultiviewSession {
    var session = chosenSession(pictures.videos)
    if let id = pictures.soundID { session.hear(id) }
    return session
  }

  private func reopen(_ pictures: LeftOpen.Pictures) {
    let session = session(of: pictures)
    present(session, as: .live(soundOn: session.soundID), from: pictures.openedFrom)
    multiview?.openedWith = pictures.openedWith
    multiview?.cameFromPlayer = pictures.cameFromPlayer
    for (id, place) in pictures.places where place > 0 { multiview?.tile(id)?.continueAt(place) }
  }
}
