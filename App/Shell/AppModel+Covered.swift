import AdAstraCore

/// A video that left the screen for another page, and what Back needs to open it again.
struct PlayerReturn {
  let video: Video
  let startAt: Double?

  var options: WatchOptions { WatchOptions(showsOffer: false, startAt: startAt) }

  init(video: Video, startAt: Double?) {
    self.video = video
    self.startAt = startAt
  }

  @MainActor init(_ model: PlayerModel) {
    let position = model.video.isLive ? 0 : model.player.position
    self.init(video: model.video, startAt: position > 0 ? position : nil)
  }
}

/// The pictures of Multiview, with what it takes to open them again as they were.
struct Pictures {
  let videos: [Video]
  let soundID: String?
  let places: [String: Double]
  let openedWith: String?
  let cameFromPlayer: Bool

  @MainActor init(_ split: MultiviewModel, showing tiles: [TileModel]) {
    videos = tiles.map(\.video)
    soundID = split.soundID
    places = Dictionary(tiles.map { ($0.id, $0.player.position) }, uniquingKeysWith: { first, _ in first })
    openedWith = split.openedWith
    cameFromPlayer = split.cameFromPlayer
  }
}

extension AppModel {
  /// The pages without the video or the pictures on top.
  var pathUnderVideo: [Page] {
    switch screen {
    case let .player(model): path.dropLast(model.fromMultiview ? 2 : 1)
    case .multiview: path.dropLast()
    default: path
    }
  }

  /// Whether the pictures were started on the Launch Together or Land Together page, which Back leads to.
  var startedOnPage: Bool { pathUnderVideo.last?.screen.isTogetherPage ?? false }

  /// Whether Back from the video or the pictures on screen leads to the place the viewer had.
  var keptPlace: Bool { isVideoOnTop && path.last?.keepsPlace == true }

  private var isVideoOnTop: Bool {
    switch screen {
    case .player, .multiview: true
    default: false
    }
  }

  /// The pages with a video on top as Back is to find it. Pictures stay only when `recordings` are among them.
  func coveredPath(keeping recordings: [TileModel] = []) -> [Page] {
    switch screen {
    case let .player(model) where !model.fromMultiview:
      return pathUnderVideo + [page(.coveredVideo(PlayerReturn(model)))]
    case .player, .multiview:
      guard let split = multiview, !startedOnPage, !recordings.isEmpty else { return pathUnderVideo }
      return pathUnderVideo + [page(.coveredPictures(Pictures(split, showing: recordings)))]
    default: return path
    }
  }

  /// Starts what is live after a return to the app. Back from it leads to what was open.
  func startLive(_ opening: Opening, showsStill: Bool = true) {
    let keepsPlace = isVideoOnTop ? keptPlace : true
    let recordings = multiview?.tiles.filter { !$0.video.isLive && !$0.playback.isOver } ?? []
    switch opening {
    case .gallery: break
    case let .player(video) where !recordings.isEmpty:
      multiview?.resume()
      openOverSplit(video, options: WatchOptions(), showsStill: true)
    case let .player(video): open(video, options: WatchOptions(), over: pathUnder(video), showsStill: showsStill, keepsPlace: keepsPlace)
    case let .multiview(videos):
      showMultiview(.live(soundOn: videos[0].id), over: coveredPath(keeping: recordings), keepsPlace: keepsPlace)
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
  func pathUnder(_ video: Video) -> [Page] {
    let under = pathUnderVideo
    guard case let .player(model) = screen, !model.fromMultiview else { return under }
    let kept = under.lastIndex { if case let .coveredVideo(back) = $0.screen { back.video.id == video.id } else { false } }
    if let kept { return Array(under[..<kept]) }
    if video.isLive { return video.id == model.video.id ? under : coveredPath() }
    if case .coveredVideo = under.last?.screen { return under.dropLast() }
    return under
  }

  /// Back from a mode turned on in Multiview: the pictures as they were before it.
  func leaveMode() -> Bool {
    guard let multiview, multiview.together.isOn, !startedOnPage, let pictures = multiview.beforeMode else { return false }
    noteViewerActed()
    // What the viewer changed during the mode is not the arrangement that closing keeps.
    multiview.session = session(of: pictures)
    reopen(pictures, over: pathUnderVideo)
    return true
  }

  private func session(of pictures: Pictures) -> MultiviewSession {
    var session = chosenSession(pictures.videos)
    if let id = pictures.soundID { session.hear(id) }
    return session
  }

  func reopen(_ pictures: Pictures, over pages: [Page], keepsPlace: Bool? = nil) {
    let session = session(of: pictures)
    present(session, as: .live(soundOn: session.soundID), over: pages, keepsPlace: keepsPlace)
    multiview?.openedWith = pictures.openedWith
    multiview?.cameFromPlayer = pictures.cameFromPlayer
    for (id, place) in pictures.places where place > 0 { multiview?.tile(id)?.continueAt(place) }
  }
}
