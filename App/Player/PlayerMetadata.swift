import AVFoundation
import AdAstraCore

struct PlayerMetadata: Equatable {
  var title: String
  var subtitle: String?
  var description: String
  var date: Date

  init(video: Video, subtitle: String?, showsExplanation: Bool) {
    title = video.title
    self.subtitle = subtitle
    description = Self.description(
      facts: Self.facts(for: video),
      title: video.title,
      explanation: showsExplanation ? video.description : nil
    )
    date = video.date
  }

  static func description(facts: String, title: String, explanation: String?) -> String {
    let lead = facts.isEmpty ? title : facts
    guard let explanation, !explanation.isEmpty else { return lead }
    return lead + "\n" + explanation
  }

  static func facts(
    for video: Video,
    locale: Locale = .autoupdatingCurrent,
    timeZone: TimeZone = .autoupdatingCurrent
  ) -> String {
    let when = video.date.formatted(
      Date.FormatStyle(
        date: .abbreviated, time: .shortened, locale: locale, calendar: .autoupdatingCurrent, timeZone: timeZone))
    if video.isLive { return "Live broadcast, started \(when)" }
    return "\(video.kind == .broadcast ? "Broadcast" : "Video"), \(when)"
  }

  var externalMetadata: [AVMetadataItem] {
    var items = [
      Self.item(.commonIdentifierTitle, title as NSString),
      Self.item(.commonIdentifierDescription, description as NSString),
      Self.item(.commonIdentifierCreationDate, date as NSDate),
    ]
    if let subtitle { items.append(Self.item(.iTunesMetadataTrackSubTitle, subtitle as NSString)) }
    return items
  }

  private static func item(_ identifier: AVMetadataIdentifier, _ value: any NSCopying & NSObjectProtocol) -> AVMetadataItem {
    let item = AVMutableMetadataItem()
    item.identifier = identifier
    item.value = value
    item.extendedLanguageTag = "und"
    return item
  }
}
