import AdAstraCore
import Foundation

extension AppModel {
  enum Landing {
    case rules(Opening)
    case watch(Video, showsStill: Bool)
    case multiview(soundOn: String)
    case countdown(String)
    case together(Video, Video)
    case page(Video)
  }

  func landing(for link: DeepLink, in catalog: Catalog, now: Date) -> Landing? {
    let playable = VideoList.videos(in: catalog, now: now)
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
      return .page(video)
    case let .countdown(launchID):
      return catalog.launches.contains { $0.id == launchID } ? .countdown(launchID) : nil
    case let .together(first, second):
      guard let one = playable.first(where: { $0.id == first }), let two = playable.first(where: { $0.id == second }),
            TogetherPair.canPair(one, two, in: catalog)
      else { return nil }
      return .together(one, two)
    }
  }

  func perform(_ landing: Landing) {
    switch landing {
    case let .rules(opening):
      follow(opening)
    case let .watch(video, showsStill):
      open(video, options: WatchOptions(), origin: .gallery, showsStill: showsStill)
    case let .multiview(id):
      showMultiview(.live(soundOn: id))
    case let .countdown(launchID):
      show(.countdown(launchID: launchID))
      hold(linkedLaunch: launchID)
    case let .together(first, second):
      showTogether(first, second)
    case let .page(video):
      show(.mission(MissionPlace(video: video, from: .gallery)))
    }
  }

  private func follow(_ opening: Opening) {
    switch opening {
    case .gallery:
      if case .gallery = screen { return }
      show(.gallery(focus: nil))
    case let .player(video):
      open(video, options: WatchOptions(), origin: currentOrigin, showsStill: true)
    case let .multiview(videos):
      showMultiview(.live(soundOn: videos[0].id))
    }
  }
}
