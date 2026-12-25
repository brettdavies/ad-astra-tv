import Foundation

enum VideoCountLine {
  /// Plain words for the page at rest. With no posted video anywhere, nothing is said about them.
  static func make(videos: [Video], filters: VideoFilters, hasPostedVideos: Bool) -> String {
    let count = videos.count
    guard hasPostedVideos else { return noun(count, "broadcast") }
    if filters.showsBroadcasts, filters.showsVideos { return noun(count, "video") }
    if filters.showsBroadcasts { return noun(count, "broadcast") + ". Posted videos are off in Settings." }
    let word = videos.contains(where: \.isLive) ? "video" : "posted video"
    return noun(count, word) + ". Broadcasts are off in Settings."
  }

  private static func noun(_ count: Int, _ word: String) -> String {
    "\(count) \(word)\(count == 1 ? "" : "s")"
  }
}
