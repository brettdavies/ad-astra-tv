import AdAstraCore

struct ShortVersionCard: Equatable {
  let title: String
  let detail: String
  let spoken: String
  let isRunning: Bool

  init(reel: ClipReel, isLive: Bool, isRunning: Bool) {
    let action: InfoAction = isRunning ? .stopShortVersion : isLive ? .catchUp : .shortVersion
    title = InfoActions.title(for: action, isLive: isLive)
    let parts = "\(reel.parts.count) parts"
    detail = "\(parts), \(reel.minutes) min"
    spoken = "\(title), \(parts), \(reel.minutes) \(reel.minutes == 1 ? "minute" : "minutes")"
    self.isRunning = isRunning
  }
}
