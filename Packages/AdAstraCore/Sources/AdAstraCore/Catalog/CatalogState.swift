public enum Freshness: Sendable, Equatable {
  case fresh
  case saved
}

public enum CatalogState: Sendable, Equatable {
  case waiting
  case ready(Catalog, Freshness)
  case noConnection(Catalog?)
  case unavailable
}

public enum CatalogEvent: Sendable, Equatable {
  case wentLive([Video])
  case ended([Video])
  case removed([Video])
}
