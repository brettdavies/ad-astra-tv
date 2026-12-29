import AdAstraCore
import Foundation

@MainActor
final class AppServices {
  let time: CorrectedTime
  let fetcher: any Fetcher
  let reachability: any Reachability
  let makePlayer: @MainActor () -> any PlayerControlling
  let catalog: CatalogStore
  let savedPlaces: SavedPlaces
  let preferences: Preferences
  let launches: LaunchStore
  var retry: Task<Void, Never>?

  init(
    time: CorrectedTime,
    fetcher: any Fetcher,
    reachability: any Reachability,
    makePlayer: @escaping @MainActor () -> any PlayerControlling,
    catalog: CatalogStore,
    savedPlaces: SavedPlaces,
    preferences: Preferences,
    launches: LaunchStore
  ) {
    self.time = time
    self.fetcher = fetcher
    self.reachability = reachability
    self.makePlayer = makePlayer
    self.catalog = catalog
    self.savedPlaces = savedPlaces
    self.preferences = preferences
    self.launches = launches
  }

  func launchWords(for launchID: String?) -> LaunchWords {
    let entry = launchID.flatMap { id in catalog.state.catalog?.launches.first { $0.id == id } }
    return LaunchWords(usesTerms: preferences.spaceflightTerms, launch: entry)
  }
}

extension AppServices {
  static func live(bundle: Bundle = .main) throws -> AppServices {
    let location = try CatalogLocation(bundle: bundle)
    #if DEBUG
    let isDebug = true
    #else
    let isDebug = false
    #endif
    let hosts = location.streamHosts(isDebug: isDebug)
    let time = CorrectedTime(base: SystemTime())
    let fetcher = URLSessionFetcher()
    let folder = URL.cachesDirectory.appending(path: "AdAstraTV", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let reachability: any Reachability
    #if DEBUG
    if LaunchArguments.resetsSavedState { resetSavedState(folder: folder) }
    let losesConnection = LaunchArguments.losesConnection
    reachability = LaunchArguments.isOffline || losesConnection
      ? OfflineReachability(isOnline: losesConnection) : NetworkReachability()
    ImageStore.shared.isOffline = LaunchArguments.isOffline
    #else
    reachability = NetworkReachability()
    #endif
    return AppServices(
      time: time,
      fetcher: fetcher,
      reachability: reachability,
      makePlayer: { StreamPlayer(hosts: hosts) },
      catalog: CatalogStore(
        location: location, isDebug: isDebug, fetcher: fetcher, time: time, reachability: reachability,
        folder: folder
      ),
      savedPlaces: SavedPlaces(defaults: .standard),
      preferences: Preferences(defaults: .standard, shared: ShelfStyle.sharedDefaults(in: bundle)),
      launches: LaunchStore(location: location, fetcher: fetcher, time: time)
    )
  }
}
