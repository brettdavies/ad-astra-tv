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

  init(
    video: Video, placeSeconds: Double?, now: Date, calendar: Calendar, isPlaying: Bool = false, showsDate: Bool = false
  ) {
    self.video = video
    caption = showsDate && !video.isLive
      ? LaunchDateText.day(video.date, calendar: calendar)
      : GalleryRules.caption(for: video, now: now, calendar: calendar)
    let spoken = GalleryRules.label(for: video, placeSeconds: placeSeconds)
    label = isPlaying ? "\(spoken), playing" : spoken
    progress = GalleryRules.progress(of: video, placeSeconds: placeSeconds)
  }
}
