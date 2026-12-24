import AdAstraCore
import Foundation
import TVServices

struct ShelfSignal {
  var reload: () -> Void = { TVTopShelfContentProvider.topShelfContentDidChange() }
  fileprivate(set) var lastShown: [ShelfItem]?
}

extension AppModel {
  /// The shelf is compared as the system would draw it, without expiry times: those move with every refresh.
  func updateShelf(for state: CatalogState) {
    guard case let .ready(catalog, .fresh) = state else { return }
    let items = ShelfPlan.items(in: catalog, now: services.time.now, calendar: .autoupdatingCurrent)
    let shown = items.map(\.withoutExpiry)
    guard shown != shelf.lastShown else { return }
    shelf.lastShown = shown
    shelf.reload()
  }

  func setShelfStyle(_ style: ShelfStyle) {
    services.preferences.shelfStyle = style
    shelf.reload()
  }
}
