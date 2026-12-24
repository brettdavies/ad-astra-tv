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

  /// What Select does on a card: play when it can, else the screen the card names.
  public var selectLink: URL { playLink ?? moreInfoLink }

  /// What the system draws, so two shelves compare equal when only their expiry times moved.
  public var withoutExpiry: ShelfItem {
    ShelfItem(
      identifier: identifier, section: section, contextTitle: contextTitle, title: title, imageURL: imageURL,
      expiration: nil, playLink: playLink, moreInfoLink: moreInfoLink
    )
  }
}
