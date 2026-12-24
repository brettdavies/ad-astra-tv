import Foundation

public extension CatalogEvent {
  static func changes(from old: Catalog, to new: Catalog) -> [CatalogEvent] {
    let before = Dictionary(old.videos.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    let remaining = Set(new.videos.map(\.id))
    let wentLive = new.videos.filter { $0.isLive && before[$0.id]?.isLive != true }
      .sorted { $0.date > $1.date }
    let ended = new.videos.filter { $0.state == .ended && before[$0.id]?.isLive == true }
    let removed = old.videos.filter { !remaining.contains($0.id) }
    return [
      wentLive.isEmpty ? nil : .wentLive(wentLive),
      ended.isEmpty ? nil : .ended(ended),
      removed.isEmpty ? nil : .removed(removed),
    ].compactMap(\.self)
  }

  var isRemoval: Bool {
    if case .removed = self { true } else { false }
  }
}

struct EventBaseline: Sendable {
  private var last: Catalog?

  var hasFresh: Bool { last != nil }

  mutating func advance(to shown: Catalog, complete: Bool) -> [CatalogEvent] {
    let events = last.map { CatalogEvent.changes(from: $0, to: shown) } ?? []
    guard complete else {
      var held = shown
      if let last {
        let present = Set(shown.videos.map(\.id))
        held.videos += last.videos.filter { !present.contains($0.id) }.prefix(CatalogDecoder.maxVideos)
      }
      last = held
      return events.filter { !$0.isRemoval }
    }
    last = shown
    return events
  }
}
