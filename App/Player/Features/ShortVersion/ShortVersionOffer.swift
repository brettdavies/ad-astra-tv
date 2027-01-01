import AdAstraCore
import Foundation

@MainActor
struct ShortVersionOffer {
  private let video: Video
  private let services: AppServices
  private var held: String?
  private var isReleased = false
  private var lastLiveEdge: Date?
  private(set) var reel: ClipReel?

  var isOffered: Bool { reel != nil }

  init(context: any PlayerContext) {
    video = context.video
    services = context.services
  }

  mutating func refresh(player: any PlayerControlling, catalog: Catalog?) {
    ask(in: catalog)
    guard let id = held else { return }
    let isLive = video.isLive
    if isLive, let reached = liveEdge(of: player) { lastLiveEdge = reached }
    let edge = isLive ? lastLiveEdge : nil
    guard !isLive || edge != nil else {
      reel = nil
      return
    }
    let end = isLive ? nil : liveEdge(of: player)
    reel = Self.reel(of: id, isLive: isLive, liveEdge: edge, recordingEnd: end, in: services)
  }

  /// What there is to play of a launch whose file has been read.
  static func reel(
    of launchID: String, isLive: Bool = false, liveEdge edge: Date? = nil, recordingEnd: Date? = nil, in services: AppServices
  ) -> ClipReel? {
    let moments = Moments.list(
      from: services.launches.launchFile(launchID), isLive: isLive, liveEdge: edge, reached: edge,
      words: services.launchWords(for: launchID)
    )
    let reel = ClipReel(moments: moments, liveEdge: edge, recordingEnd: recordingEnd)
    return reel.isOffered ? reel : nil
  }

  mutating func release() {
    isReleased = true
    guard let id = held else { return }
    held = nil
    reel = nil
    services.launches.release(launch: id)
  }

  private mutating func ask(in catalog: Catalog?) {
    guard held == nil, !isReleased, let id = video.launchID, let url = catalog?.launchFileURL(of: video) else {
      return
    }
    services.launches.request(launch: id, at: url)
    held = id
  }

  private func liveEdge(of player: any PlayerControlling) -> Date? {
    Moments.liveEdge(currentDate: player.currentDate, position: player.position, seekable: player.seekableRange)
  }
}
