import AdAstraCore
import Foundation
import notify
import os

#if DEBUG
enum LaunchArguments {
  static var isOffline: Bool { flag("AATOffline") }
  static var losesConnection: Bool { flag("AATLosesConnection") }
  static var resetsSavedState: Bool { flag("AATReset") }
  static var showsVideos: Bool { flag("AATShowsVideos") }

  private static func flag(_ key: String) -> Bool {
    UserDefaults.standard.string(forKey: key).map { ["YES", "TRUE", "1"].contains($0.uppercased()) } ?? false
  }
}

/// Offline from the start, or from the moment a UI test posts the notification.
struct OfflineReachability: Reachability {
  private let online: OSAllocatedUnfairLock<Bool>

  init(isOnline: Bool) { online = OSAllocatedUnfairLock(initialState: isOnline) }

  var isOnline: Bool { online.withLock { $0 } }

  func changes() -> AsyncStream<Bool> {
    AsyncStream { continuation in
      var token: Int32 = 0
      notify_register_dispatch("AATLoseConnection", &token, .main) { _ in
        online.withLock { $0 = false }
        continuation.yield(false)
      }
    }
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
