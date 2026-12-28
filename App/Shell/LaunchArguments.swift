import AdAstraCore
import Foundation

#if DEBUG
enum LaunchArguments {
  static var isOffline: Bool { flag("AATOffline") }
  static var resetsSavedState: Bool { flag("AATReset") }
  static var showsVideos: Bool { flag("AATShowsVideos") }

  private static func flag(_ key: String) -> Bool {
    UserDefaults.standard.string(forKey: key).map { ["YES", "TRUE", "1"].contains($0.uppercased()) } ?? false
  }
}

struct OfflineReachability: Reachability {
  var isOnline: Bool { false }

  func changes() -> AsyncStream<Bool> {
    AsyncStream { _ in }
  }
}

extension AppServices {
  static func resetSavedState(folder: URL) {
    if let identifier = Bundle.main.bundleIdentifier {
      UserDefaults.standard.removePersistentDomain(forName: identifier)
    }
    ShelfStyle.sharedDefaults()?.removeObject(forKey: ShelfStyle.key)
    try? FileManager.default.removeItem(at: folder.appending(path: CatalogStore.savedFileName))
    try? FileManager.default.removeItem(at: folder.appending(path: CatalogStore.savedHistoryFolder))
    try? FileManager.default.removeItem(at: folder.appending(path: CatalogStore.savedPhotosName))
    ImageStore.shared.cache.removeAllCachedResponses()
    if LaunchArguments.showsVideos { Preferences(defaults: .standard).filters.showsVideos = true }
  }
}
#endif
