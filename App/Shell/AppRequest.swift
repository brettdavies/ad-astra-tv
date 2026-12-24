import AdAstraCore

struct WatchOptions: Sendable {
  var showsOffer = true
  var soundRise: Double = 0
  var startAt: Double?
  var savesPlace = true
  var isOverSplit = false
}

enum GalleryFocus: Sendable, Equatable {
  case video(String), nextLaunch, multiview, settings, allVideos, launchTogether
}

enum AppAlert: Sendable {
  case couldNotReconnect(Video), cannotPlay(Video)
}

enum MultiviewStart: Sendable {
  case live(soundOn: String?), with(Video), together([Video])
}

enum AppRequest: Sendable {
  case watch(Video, WatchOptions)
  case leavePlayer(alert: AppAlert?)
  case gallery(focus: GalleryFocus?)
  case multiview(MultiviewStart)
  case countdown(launchID: String)
  case settings, allVideos, launchTogether
  case launchTogetherWith(Video)
}
