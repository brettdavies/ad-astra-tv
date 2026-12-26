import AdAstraCore

extension AppAlert {
  var title: String {
    switch self {
    case .couldNotReconnect: "Couldn't Reconnect"
    case .cannotPlay: "This Video Can't Play"
    case .linkIsGone(.countdown): "Countdown Not Available"
    case .linkIsGone: "Video Not Available"
    case let .hasEnded(video): "\(video.shortName) has ended"
    }
  }

  var message: String? {
    switch self {
    case let .couldNotReconnect(video): "\(video.title) isn't coming back yet."
    case let .cannotPlay(video): "\(video.title) can't be played right now."
    case .linkIsGone(.countdown): "This countdown isn't available any more."
    case .linkIsGone: "This video isn't available any more."
    case .hasEnded: nil
    }
  }
}

struct AlertAction {
  let title: String
  var message: String?
  let request: AppRequest
}

extension AppModel {
  /// The alert's first button. The other one, and Back, stay on the screen behind it.
  func next(after alert: AppAlert) -> AlertAction? {
    switch alert {
    case let .couldNotReconnect(video), let .cannotPlay(video):
      return AlertAction(title: "Try Again", request: .watch(video, WatchOptions()))
    case .linkIsGone:
      return AlertAction(title: "All Videos", request: .allVideos)
    case let .hasEnded(video):
      if case .multiview = screen { return nil }
      guard let catalog = services.catalog.state.catalog else { return nil }
      let live = OpeningRules.liveVideos(in: catalog, now: services.time.now).filter { $0.id != video.id }
      if let request = AppRequest.watchLive(live) {
        let words = live.count == 1 ? "\(live[0].shortName) is live." : "\(live.count) broadcasts are live."
        return AlertAction(title: ControlButton.watchLive.title, message: words, request: request)
      }
      let newest = catalog.videos.first { $0.id == video.id }
      guard let newest, newest.state == .ended, newest.streamURL != nil else { return nil }
      return AlertAction(title: ControlButton.playFromStart.title, request: .watch(newest, WatchOptions(startAt: 0)))
    }
  }
}
