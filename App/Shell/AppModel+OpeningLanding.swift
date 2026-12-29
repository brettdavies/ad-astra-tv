import AdAstraCore
import Foundation

extension AppModel {
  enum Landing {
    case rules(Opening)
    case watch(Video, showsStill: Bool)
    case multiview(soundOn: String)
    case countdown(String)
    case together(Video, Video)
    case gallery(focus: String)
    case allVideos(focus: String?)
    case page(Video)
  }

  func landing(for link: DeepLink, in catalog: Catalog, now: Date) -> Landing? {
    let playable = VideoList.videos(in: catalog, filters: VideoFilters(), now: now)
    switch link {
    case .open:
      return .rules(openingRules(in: catalog, now: now))
    case let .play(id):
      guard let video = playable.first(where: { $0.id == id }) else { return nil }
      guard video.isLive else { return .watch(video, showsStill: false) }
      return playable.filter(\.isLive).count > 1 ? .multiview(soundOn: id) : .watch(video, showsStill: true)
    case let .video(id):
      guard let video = playable.first(where: { $0.id == id }) else { return nil }
      if video.isLive { return landing(for: .play(id), in: catalog, now: now) }
      return video.isFinishedBroadcast ? .page(video) : shownLanding(of: id, in: catalog, now: now)
    case let .countdown(launchID):
      return catalog.launches.contains { $0.id == launchID } ? .countdown(launchID) : nil
    case let .together(first, second):
      guard let one = playable.first(where: { $0.id == first }), let two = playable.first(where: { $0.id == second }),
            TogetherPair.canPair(one, two, in: catalog)
      else { return nil }
      return .together(one, two)
    }
  }

  private func shownLanding(of id: String, in catalog: Catalog, now: Date) -> Landing {
    let filters = services.preferences.filters
    if GalleryRules.row(in: catalog, filters: filters, now: now).contains(where: { $0.id == id }) {
      return .gallery(focus: id)
    }
    let listed = VideoList.videos(in: catalog, filters: filters, now: now).contains { $0.id == id }
    return .allVideos(focus: listed ? id : nil)
  }

  private func choice(showing id: String?) -> LaunchChoice {
    guard let id, let catalog = services.catalog.state.catalog, let video = catalog.videos.first(where: { $0.id == id })
    else { return LaunchChoice() }
    return LaunchNarrowing.choice(
      showing: video, in: catalog, filters: services.preferences.filters, now: services.time.now,
      calendar: .autoupdatingCurrent
    )
  }

  func perform(_ landing: Landing) {
    switch landing {
    case let .rules(opening):
      follow(opening)
    case let .watch(video, showsStill):
      open(video, options: WatchOptions(), over: [], showsStill: showsStill, keepsPlace: false)
    case let .multiview(id):
      showMultiview(.live(soundOn: id), over: [], keepsPlace: false)
    case let .countdown(launchID):
      show(.countdown(launchID: launchID), over: [])
      hold(linkedLaunch: launchID)
    case let .together(first, second):
      showTogether(first, second)
    case let .gallery(id):
      viewerActed = true
      showGallery(on: .video(id))
    case let .allVideos(id):
      viewerActed = true
      launchChoice = choice(showing: id)
      show(.allVideos, over: [])
      returnFocus = id.map(GalleryFocus.video)
    case let .page(video):
      show(.mission(video), over: [])
    }
  }

  private func follow(_ opening: Opening) {
    switch opening {
    case .gallery:
      if case .gallery = screen { return }
      showGallery(on: .firstStill)
    case let .player(video):
      open(video, options: WatchOptions(), over: [], showsStill: true, keepsPlace: false)
    case let .multiview(videos):
      showMultiview(.live(soundOn: videos[0].id), over: [], keepsPlace: false)
    }
  }
}
