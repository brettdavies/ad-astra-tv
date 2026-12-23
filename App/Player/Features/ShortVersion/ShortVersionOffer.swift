import AdAstraCore
import Foundation

@MainActor
struct ShortVersionOffer {
  private let video: Video
  private let store: LaunchStore
  private var held: String?
  private var isReleased = false
  private var lastLiveEdge: Date?
  private(set) var reel: ClipReel?

  var isOffered: Bool { reel != nil }

  init(context: any PlayerContext) {
    video = context.video
    store = context.services.launches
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
    let moments = Moments.list(from: store.launchFile(id), isLive: isLive, liveEdge: edge)
    let next = ClipReel(moments: moments, liveEdge: edge)
    reel = next.isOffered ? next : nil
  }

  mutating func release() {
    isReleased = true
    guard let id = held else { return }
    held = nil
    reel = nil
    store.release(launch: id)
  }

  private mutating func ask(in catalog: Catalog?) {
    guard held == nil, !isReleased, let id = video.launchID, let url = catalog?.launches.first(where: { $0.id == id })?.url else {
      return
    }
    store.request(launch: id, at: url)
    held = id
  }

  private func liveEdge(of player: any PlayerControlling) -> Date? {
    Moments.liveEdge(currentDate: player.currentDate, position: player.position, seekable: player.seekableRange)
  }
}
