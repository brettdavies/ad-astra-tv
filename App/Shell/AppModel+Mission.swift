import AdAstraCore
import Foundation

/// The buttons of a mission's page, in the order of their row. Watch and Resume are one, so focus stays on it when a
/// saved place comes or goes.
enum MissionButton {
  case first, fromStart, shortVersion

  static func row(hasPlace: Bool, hasShortVersion: Bool) -> [MissionButton] {
    [.first] + (hasPlace ? [.fromStart] : []) + (hasShortVersion ? [.shortVersion] : [])
  }

  var options: WatchOptions {
    WatchOptions(showsOffer: false, startAt: self == .first ? nil : 0, startsShortVersion: self == .shortVersion)
  }
}

/// A mission's page. It keeps the video, because a list on its way to a new history file can lack one for a while.
struct MissionPlace: Equatable {
  let video: Video
  let from: Origin
  var focus = MissionButton.first
}

extension AppModel {
  /// A finished broadcast has a page. Anything else plays.
  func openPage(of video: Video) {
    guard video.kind == .broadcast, video.state == .ended else { return handle(.watch(video, WatchOptions())) }
    noteViewerActed()
    show(.mission(MissionPlace(video: video, from: currentOrigin)))
  }

  /// The page on screen, with the button that has focus. A page on its way out can still report its own.
  var missionPlace: MissionPlace? {
    guard case let .mission(place) = screen else { return nil }
    if case let .mission(reported) = placeOnPage, reported.video.id == place.video.id { return reported }
    return place
  }

  func press(_ button: MissionButton) {
    guard var place = missionPlace else { return }
    place.focus = button
    placeOnPage = .mission(place)
    handle(.watch(services.listed(place.video), button.options))
  }

  func leaveMission() {
    guard let place = missionPlace else { return }
    noteViewerActed()
    goBack(to: place.from, on: place.video.id)
  }

  func leaveMissionIfGone(_ removed: [Video]) {
    guard let place = missionPlace, removed.contains(where: { $0.id == place.video.id }) else { return }
    goBack(to: place.from, on: place.video.id)
    report(.video(place.video.id))
  }

  /// The launch file stays while the page shows or Back leads to it, so that the page returns whole.
  func keepMissionFile() {
    var wanted: [String: URL] = [:]
    if let video = missionBehind?.video, let id = video.launchID {
      wanted[id] = services.catalog.state.catalog?.launchFileURL(of: video) ?? missionFiles.address(of: id)
    }
    missionFiles.sync(to: wanted, store: services.launches)
  }

  /// The page that Back leads to in the end, past any broadcasts opened over each other.
  private var missionBehind: MissionPlace? {
    var origin = currentOrigin
    var kept = leftOpen
    while origin == .leftOpen, let open = kept.popLast() {
      origin = switch open {
      case let .video(back): back.origin
      case let .pictures(pictures): pictures.openedFrom
      case .page: .gallery
      }
    }
    return if case let .mission(place) = origin { place } else { nil }
  }
}

extension AppServices {
  /// The video as the list has it now.
  func listed(_ video: Video) -> Video {
    catalog.state.catalog?.videos.first { $0.id == video.id } ?? video
  }
}
