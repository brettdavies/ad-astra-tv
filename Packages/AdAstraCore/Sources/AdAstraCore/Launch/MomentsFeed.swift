import Foundation

@MainActor
public final class MomentsFeed {
  private let video: Video
  private let store: LaunchStore
  private var held: String?
  private var isReleased = false

  public init(video: Video, store: LaunchStore) {
    self.video = video
    self.store = store
  }

  public var launchFile: LaunchFile? { held.flatMap { store.launchFile($0) } }

  /// Asks once, as soon as the address is known; the Catalog may not be ready when the feature is made.
  public func ask(in catalog: Catalog?) {
    guard held == nil, !isReleased, let id = video.launchID, let url = catalog?.launchFileURL(of: video) else { return }
    store.request(launch: id, at: url)
    held = id
  }

  public func release() {
    guard !isReleased else { return }
    isReleased = true
    if let held { store.release(launch: held) }
    held = nil
  }
}
