import Foundation

public struct ShelfItem: Sendable, Equatable {
  public let identifier: String
  public let section: String
  public let contextTitle: String
  public let title: String
  public let imageURL: URL?
  public let expiration: Date?
  public let playLink: URL?
  public let moreInfoLink: URL
  /// What the full-screen style writes under the title; nil when there is nothing true to say.
  public let summary: String?
  public let creationDate: Date?
  /// Seconds; nil for anything that has no fixed length.
  public let duration: Double?

  /// What Select does on a card: play when it can, else the screen the card names.
  public var selectLink: URL { playLink ?? moreInfoLink }

  /// What the system draws, so two shelves compare equal when only their expiry times moved.
  public var withoutExpiry: ShelfItem {
    ShelfItem(
      identifier: identifier, section: section, contextTitle: contextTitle, title: title, imageURL: imageURL,
      expiration: nil, playLink: playLink, moreInfoLink: moreInfoLink, summary: summary, creationDate: creationDate,
      duration: duration
    )
  }
}
