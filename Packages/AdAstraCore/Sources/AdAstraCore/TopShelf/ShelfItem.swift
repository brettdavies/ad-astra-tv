import Foundation

public struct ShelfItem: Sendable, Equatable {
  public let identifier: String
  public let section: String
  public let contextTitle: String
  public let title: String
  /// What VoiceOver says in the full-screen style, whose words can be part of the picture.
  public let label: String
  public let fullImageURL: URL?
  public let cardImageURL: URL?
  public private(set) var expiration: Date?
  public let playLink: URL?
  public let moreInfoLink: URL
  /// What the full-screen style writes under the title; nil when there is nothing true to say.
  public let summary: String?
  public let creationDate: Date?
  /// Seconds; nil for anything that has no fixed length.
  public let duration: Double?
  /// Stands in for the title in the full-screen style when a clip plays, because the clip draws the title itself.
  public internal(set) var clipTitle: String?
  /// Plays after the picture in the full-screen style.
  public internal(set) var clipURL: URL?

  /// Whether Select on a card opens the video's page, though it could play.
  var opensPage = false

  /// What Select does on a card: play when it can and has no page to open, else the screen the card names.
  public var selectLink: URL { opensPage ? moreInfoLink : playLink ?? moreInfoLink }

  /// What the system draws, so two shelves compare equal when only their expiry times moved.
  public var withoutExpiry: ShelfItem {
    var item = self
    item.expiration = nil
    return item
  }
}
