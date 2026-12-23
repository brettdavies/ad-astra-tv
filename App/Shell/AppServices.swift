import AdAstraCore

@MainActor
final class AppServices {
  let time: CorrectedTime
  let fetcher: any Fetcher
  let reachability: any Reachability
  let makePlayer: @MainActor () -> any PlayerControlling
  let catalog: CatalogStore
  let savedPlaces: SavedPlaces
  let preferences: Preferences

  init(
    time: CorrectedTime,
    fetcher: any Fetcher,
    reachability: any Reachability,
    makePlayer: @escaping @MainActor () -> any PlayerControlling,
    catalog: CatalogStore,
    savedPlaces: SavedPlaces,
    preferences: Preferences
  ) {
    self.time = time
    self.fetcher = fetcher
    self.reachability = reachability
    self.makePlayer = makePlayer
    self.catalog = catalog
    self.savedPlaces = savedPlaces
    self.preferences = preferences
  }
}
