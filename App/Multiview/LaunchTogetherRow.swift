import AdAstraCore
import Foundation

extension LaunchTogether {
  /// The launch files of the pictures the Add Video row may show; each is read until the controls close.
  func syncRowFiles(_ candidates: [Video]) {
    guard let catalog = services.catalog.state.catalog else { return releaseRowFiles() }
    var wanted: [String: URL] = [:]
    for video in candidates {
      if let id = video.launchID, let url = catalog.launchFileURL(of: video) { wanted[id] = url }
    }
    rowFiles.sync(to: wanted, store: services.launches)
  }

  func releaseRowFiles() {
    rowFiles.releaseAll(store: services.launches)
  }
}
