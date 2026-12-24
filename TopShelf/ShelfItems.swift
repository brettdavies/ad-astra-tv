import AdAstraCore
import Foundation
import TVServices

enum ShelfItems {
  static func content(for items: [ShelfItem]) -> TVTopShelfSectionedContent? {
    guard !items.isEmpty else { return nil }
    let sections = ShelfSection.grouping(items).map { section in
      let collection = TVTopShelfItemCollection(items: section.items.map(card(for:)))
      collection.title = section.title
      return collection
    }
    return TVTopShelfSectionedContent(sections: sections)
  }

  private static func card(for item: ShelfItem) -> TVTopShelfSectionedItem {
    let card = TVTopShelfSectionedItem(identifier: item.identifier)
    card.title = item.title
    card.imageShape = .hdtv
    // No expirationDate: the system captions a focused card that has one "N minutes Left" in place of its title.
    card.playAction = item.playLink.map { TVTopShelfAction(url: $0) }
    card.displayAction = TVTopShelfAction(url: item.selectLink)
    let picture = item.imageURL ?? Bundle.main.url(forResource: "ShelfPicture", withExtension: "png")
    card.setImageURL(picture, for: .screenScale1x)
    card.setImageURL(picture, for: .screenScale2x)
    return card
  }
}
