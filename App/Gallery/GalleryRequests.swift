import AdAstraCore

extension AppRequest {
  static func watchLive(_ live: [Video]) -> AppRequest? {
    switch live.count {
    case 0: nil
    case 1: .watch(live[0], WatchOptions())
    default: .multiview(.live(soundOn: nil))
    }
  }
}
