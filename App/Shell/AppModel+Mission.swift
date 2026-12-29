import AdAstraCore
import Foundation

/// The buttons of a mission's page, in the order of their row. Watch and Resume are one, so focus stays on it when a
/// saved place comes or goes.
enum MissionButton {
  case first, fromStart, shortVersion, multiview

  static func row(hasPlace: Bool, hasShortVersion: Bool) -> [MissionButton] {
    [.first] + (hasPlace ? [.fromStart] : []) + (hasShortVersion ? [.shortVersion] : []) + [.multiview]
  }

  /// A button can leave its row while its video plays: a place under a minute isn't kept.
  func ifShown(in row: [MissionButton]) -> MissionButton { row.contains(self) ? self : .first }

  var options: WatchOptions {
    WatchOptions(showsOffer: false, startAt: self == .first ? nil : 0, startsShortVersion: self == .shortVersion)
  }
}

extension AppModel {
  /// A finished broadcast has a page. Anything else plays.
  func openPage(of video: Video) {
    guard video.isFinishedBroadcast else { return handle(.watch(video, WatchOptions())) }
    noteViewerActed()
    show(.mission(video))
  }

  /// The video of the page on screen. The page keeps it, because a list on its way to a new history file can lack one for
  /// a while.
  var missionVideo: Video? {
    if case let .mission(video) = screen { video } else { nil }
  }

  func press(_ button: MissionButton) {
    guard let video = missionVideo.map(services.listed) else { return }
    handle(button == .multiview ? .multiview(.with(video)) : .watch(video, button.options))
  }

  func press(_ mode: JoinableMode) {
    guard let video = missionVideo.map(services.listed), let catalog = services.catalog.state.catalog,
          let request = mode.request(for: video, in: catalog) else { return }
    handle(request)
  }

  func noteRemoved(_ videos: [Video]) {
    removedIDs.formUnion(videos.map(\.id))
    if let video = missionVideo, isGone(video) { goBack(to: path, on: .video(video.id)) }
  }

  func isGone(_ video: Video) -> Bool {
    let isListed = services.catalog.state.catalog?.videos.contains { $0.id == video.id } ?? false
    return removedIDs.contains(video.id) && !isListed
  }

  /// The launch file stays while the page shows or Back leads to it, so that the page returns whole.
  func keepMissionFile() {
    var wanted: [String: URL] = [:]
    let videos = path.compactMap { if case let .mission(video) = $0.screen { video } else { nil } }
    if let video = videos.last, let id = video.launchID {
      wanted[id] = services.catalog.state.catalog?.launchFileURL(of: video) ?? missionFiles.address(of: id)
    }
    missionFiles.sync(to: wanted, store: services.launches)
  }
}

extension AppServices {
  /// The video as the list has it now.
  func listed(_ video: Video) -> Video {
    catalog.state.catalog?.videos.first { $0.id == video.id } ?? video
  }
}
