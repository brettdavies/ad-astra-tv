import AdAstraCore
import Foundation

struct StillRowItem: Identifiable {
  let video: Video
  let caption: String
  let label: String
  let progress: Double?

  var id: String { video.id }
  var isLive: Bool { video.isLive }
  var pictureURL: URL? { video.images.small ?? video.images.wide }

  init(video: Video, placeSeconds: Double?, now: Date, calendar: Calendar) {
    self.video = video
    caption = GalleryRules.caption(for: video, now: now, calendar: calendar)
    label = GalleryRules.label(for: video, placeSeconds: placeSeconds)
    progress = GalleryRules.progress(of: video, placeSeconds: placeSeconds)
  }
}
