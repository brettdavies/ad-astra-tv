import AdAstraCore
import Foundation

struct StillRowItem: Identifiable {
  let video: Video
  let caption: String
  let label: String
  let progress: Double?
  let chosenPosition: Int?

  var id: String { video.id }
  var isLive: Bool { video.isLive }
  var pictureURL: URL? { video.images.small ?? video.images.wide }

  init(
    video: Video, placeSeconds: Double?, now: Date, calendar: Calendar, isPlaying: Bool = false, showsDate: Bool = false,
    chosenPosition: Int? = nil
  ) {
    self.video = video
    self.chosenPosition = chosenPosition
    let day = showsDate && !video.isLive ? LaunchDateText.day(video.date, calendar: calendar) : nil
    caption = day ?? GalleryRules.caption(for: video, now: now, calendar: calendar)
    let said = GalleryRules.label(for: video, placeSeconds: placeSeconds)
    var spoken = day.map { "\(said), \($0)" } ?? said
    if let chosenPosition { spoken += ", " + TogetherWords.chosenLabel(position: chosenPosition) }
    label = isPlaying ? "\(spoken), playing" : spoken
    progress = GalleryRules.progress(of: video, placeSeconds: placeSeconds)
  }
}
