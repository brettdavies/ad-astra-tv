import AdAstraCore
import Foundation

extension LaunchTogether {
  /// The launch files of the pictures the Add Video row may show; each is read until the controls close.
  func syncRowFiles(_ candidates: [Video]) {
    guard let catalog = services.catalog.state.catalog else { return releaseRowFiles() }
    var wanted: [String: URL] = [:]
    for video in candidates {
      if let id = video.launchID, let url = catalog.launches.first(where: { $0.id == id })?.url { wanted[id] = url }
    }
    for id in rowFiles.subtracting(wanted.keys) { services.launches.release(launch: id) }
    for (id, url) in wanted where !rowFiles.contains(id) { services.launches.request(launch: id, at: url) }
    rowFiles = Set(wanted.keys)
  }

  func releaseRowFiles() {
    for id in rowFiles { services.launches.release(launch: id) }
    rowFiles = []
  }
}
