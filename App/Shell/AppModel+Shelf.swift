import AdAstraCore
import Foundation
import TVServices

struct ShelfSignal {
  struct Key: Equatable {
    let live: [String]
    let launchID: String?
    let plannedAt: Date?
  }

  var reload: () -> Void = { TVTopShelfContentProvider.topShelfContentDidChange() }
  fileprivate(set) var lastKey: Key?
}

extension AppModel {
  /// Only what the shelf shows is compared: expiry times move with every refresh, so they are left out.
  func updateShelf(for state: CatalogState) {
    guard case let .ready(catalog, .fresh) = state else { return }
    let launchID = nextLaunch.launchID
    let key = ShelfSignal.Key(
      live: OpeningRules.liveVideos(in: catalog, now: services.time.now).map(\.id),
      launchID: launchID,
      plannedAt: launchID.flatMap { id in catalog.launches.first { $0.id == id }?.plannedLiftoffAt }
    )
    guard key != shelf.lastKey else { return }
    shelf.lastKey = key
    shelf.reload()
  }
}
