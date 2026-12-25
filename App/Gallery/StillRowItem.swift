import AdAstraCore
import Foundation

struct StillRowItem: Identifiable {
  /// The landing a Land Together still names beside its day, in the words the viewer chose.
  struct Landing {
    let title: String
    let words: LaunchWords
  }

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
    chosenPosition: Int? = nil, landing: Landing? = nil
  ) {
    self.video = video
    self.chosenPosition = chosenPosition
    let day = showsDate && !video.isLive ? LaunchDateText.day(video.date, calendar: calendar) : nil
    let line = day.flatMap { day in landing.map { TogetherWords.landingLine(title: $0.title, day: day, words: $0.words) } }
    caption = line?.shown ?? day ?? GalleryRules.caption(for: video, now: now, calendar: calendar)
    let said = GalleryRules.label(for: video, placeSeconds: placeSeconds)
    var spoken = (line?.spoken ?? day).map { "\(said), \($0)" } ?? said
    if let chosenPosition { spoken += ", " + TogetherWords.chosenLabel(position: chosenPosition) }
    label = isPlaying ? "\(spoken), playing" : spoken
    progress = GalleryRules.progress(of: video, placeSeconds: placeSeconds)
  }
}
