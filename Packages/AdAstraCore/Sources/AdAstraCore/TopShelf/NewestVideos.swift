import Foundation

/// The newest few videos of a stream of them, kept in `VideoList`'s order without sorting the whole library.
struct NewestVideos {
  let limit: Int
  private(set) var videos: [Video] = []

  mutating func offer(_ video: Video) {
    let index = videos.firstIndex { Self.isNewer(video, than: $0) } ?? videos.count
    guard index < limit else { return }
    videos.insert(video, at: index)
    if videos.count > limit { videos.removeLast() }
  }

  static func isNewer(_ lhs: Video, than rhs: Video) -> Bool {
    lhs.date != rhs.date ? lhs.date > rhs.date : lhs.id < rhs.id
  }
}
