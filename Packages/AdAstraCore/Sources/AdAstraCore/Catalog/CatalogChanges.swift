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
}
