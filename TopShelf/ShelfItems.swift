import AdAstraCore
import TVServices

enum ShelfItems {
  static func content(for items: [ShelfItem]) -> TVTopShelfCarouselContent? {
    guard !items.isEmpty else { return nil }
    return TVTopShelfCarouselContent(style: .details, items: items.map(carouselItem))
  }

  private static func carouselItem(for item: ShelfItem) -> TVTopShelfCarouselItem {
    let carousel = TVTopShelfCarouselItem(identifier: item.identifier)
    carousel.contextTitle = item.contextTitle
    carousel.title = item.title
    carousel.expirationDate = item.expiration
    carousel.playAction = item.playLink.map { TVTopShelfAction(url: $0) }
    carousel.displayAction = TVTopShelfAction(url: item.moreInfoLink)
    carousel.setImageURL(item.imageURL, for: .screenScale1x)
    carousel.setImageURL(item.imageURL, for: .screenScale2x)
    return carousel
  }
}
