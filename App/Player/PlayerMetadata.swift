import AdAstraCore
import AVFoundation
import CoreMedia

struct PlayerMetadata: Equatable {
  static let titleLimit = 200
  static let explanationLimit = 2000

  var title: String
  var subtitle: String?
  var description: String?
  var date: Date
  var artwork: Data?

  /// A description or a picture makes AVKit open its panel on Info, so a video whose first tab is Moments gives neither.
  init(video: Video, subtitle: String?, showsExplanation: Bool, artwork: Data? = nil, holdsBack: Bool = false) {
    title = Self.cleaned(video.title, limit: Self.titleLimit)
    self.subtitle = subtitle
    description = holdsBack ? nil : Self.description(
      facts: Self.facts(for: video),
      title: title,
      explanation: showsExplanation ? Self.cleaned(video.description, limit: Self.explanationLimit) : nil
    )
    date = video.date
    self.artwork = holdsBack ? nil : artwork
  }

  static func cleaned(_ text: String, limit: Int) -> String {
    let scalars = text.unicodeScalars.compactMap { scalar -> Unicode.Scalar? in
      switch scalar.properties.generalCategory {
      case .control: " "
      case .format: nil
      default: scalar
      }
    }
    return String(String.UnicodeScalarView(scalars).prefix(limit))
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
        date: .abbreviated, time: .shortened, locale: locale, calendar: .autoupdatingCurrent, timeZone: timeZone
      )
    )
    if video.isLive { return "Live broadcast, started \(when)" }
    return "\(video.kind == .broadcast ? "Broadcast" : "Posted video"), \(when)"
  }

  var externalMetadata: [AVMetadataItem] {
    var items = [Self.item(.commonIdentifierTitle, title as NSString)]
    if let description { items.append(Self.item(.commonIdentifierDescription, description as NSString)) }
    items.append(Self.item(.commonIdentifierCreationDate, date as NSDate))
    if let subtitle { items.append(Self.item(.iTunesMetadataTrackSubTitle, subtitle as NSString)) }
    if let artwork {
      items.append(Self.item(.commonIdentifierArtwork, artwork as NSData, dataType: kCMMetadataBaseDataType_PNG as String))
    }
    return items
  }

  private static func item(
    _ identifier: AVMetadataIdentifier, _ value: any NSCopying & NSObjectProtocol, dataType: String? = nil
  ) -> AVMetadataItem {
    let item = AVMutableMetadataItem()
    item.identifier = identifier
    item.value = value
    item.dataType = dataType
    item.extendedLanguageTag = "und"
    return item
  }
}
