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
    let moments = Moments.list(
      from: services.launches.launchFile(id), isLive: isLive, liveEdge: edge, reached: edge,
      words: services.launchWords(for: video.launchID)
    )
    let next = ClipReel(moments: moments, liveEdge: edge)
    reel = next.isOffered ? next : nil
  }

  mutating func release() {
    isReleased = true
    guard let id = held else { return }
    held = nil
    reel = nil
    services.launches.release(launch: id)
  }

  private mutating func ask(in catalog: Catalog?) {
    guard held == nil, !isReleased, let id = video.launchID, let url = catalog?.launches.first(where: { $0.id == id })?.url else {
      return
    }
    services.launches.request(launch: id, at: url)
    held = id
  }

  private func liveEdge(of player: any PlayerControlling) -> Date? {
    Moments.liveEdge(currentDate: player.currentDate, position: player.position, seekable: player.seekableRange)
  }
}
