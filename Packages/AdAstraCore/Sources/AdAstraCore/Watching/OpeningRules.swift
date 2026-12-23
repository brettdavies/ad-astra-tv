import Foundation

public enum Opening: Sendable, Equatable {
  case gallery
  case player(Video)
  /// The newest first; the one with the sound is the first.
  case multiview([Video])
}

public enum OpeningRules {
  public static let firstTimePictures = 4

  public static func opening(in catalog: Catalog, now: Date, remembered: MultiviewMode?) -> Opening {
    let live = liveVideos(in: catalog, now: now)
    switch live.count {
    case 0: return .gallery
    case 1: return .player(live[0])
    default:
      let limit = remembered == .two ? 2 : firstTimePictures
      return .multiview(Array(live.prefix(limit)))
    }
  }

  public static func isLive(_ id: String, in catalog: Catalog, now: Date) -> Bool {
    liveVideos(in: catalog, now: now).contains { $0.id == id }
  }

  public static func isCatalogID(_ id: String) -> Bool {
    CatalogDecoder.isValidID(id)
  }

  public static func liveVideos(in catalog: Catalog, now: Date) -> [Video] {
    VideoList.videos(in: catalog, filters: VideoFilters(), now: now).filter(\.isLive)
  }
}
