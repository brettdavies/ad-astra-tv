import Foundation

@MainActor
public final class MomentsFeed {
  private enum Held {
    case launch(String)
    case moments(String)
  }

  private let video: Video
  private let store: LaunchStore
  private let allowsMomentsFile: Bool
  private var held: Held?
  private var isReleased = false

  public init(video: Video, store: LaunchStore, allowsMomentsFile: Bool) {
    self.video = video
    self.store = store
    self.allowsMomentsFile = allowsMomentsFile
  }

  public var launchFile: LaunchFile? {
    guard case let .launch(id) = held else { return nil }
    return store.launchFile(id)
  }

  public var momentsFile: MomentsFile? {
    guard case let .moments(id) = held else { return nil }
    return store.momentsFile(id)
  }

  /// Asks once, as soon as the address is known; the Catalog may not be ready when the feature is made.
  public func ask(in catalog: Catalog?) {
    guard held == nil, !isReleased else { return }
    if allowsMomentsFile, let url = video.momentsURL {
      store.request(moments: video.id, at: url)
      held = .moments(video.id)
    } else if let id = video.launchID, let url = catalog?.launches.first(where: { $0.id == id })?.url {
      store.request(launch: id, at: url)
      held = .launch(id)
    }
  }

  public func release() {
    guard !isReleased else { return }
    isReleased = true
    switch held {
    case let .launch(id): store.release(launch: id)
    case let .moments(id): store.release(moments: id)
    case nil: break
    }
    held = nil
  }
}
