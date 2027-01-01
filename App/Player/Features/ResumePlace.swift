import AdAstraCore

@MainActor
final class ResumePlace: PlayerFeature {
  private let context: any PlayerContext
  private let place: Double?
  private var wasReady = false
  private var wentAway = false
  private var jump: Task<Void, Never>?

  var chrome: PlayerChrome {
    var chrome = PlayerChrome()
    if place != nil { chrome.infoActions[.fromStart] = { [weak self] in self?.playFromStart() } }
    return chrome
  }

  init(context: any PlayerContext) {
    self.context = context
    place = Self.place(in: context)
  }

  static func place(in context: any PlayerContext) -> Double? {
    let wanted = context.options.startAt ?? context.services.savedPlaces.place(for: context.video.id)
    return context.video.isLive || (context.fromMultiview && !context.options.isOverSplit) ? nil : wanted.flatMap { $0 > 0 ? $0 : nil }
  }

  func handle(_ signal: PlayerSignal) {
    switch signal {
    case .playback(.ready):
      // The player can report its first frame before it reports ready.
      guard !wasReady else { return }
      wasReady = true
      if let place { resume(at: place) }
    case .background:
      wentAway = true
    default:
      break
    }
  }

  func close() {
    jump?.cancel()
  }

  private func resume(at seconds: Double) {
    let player = context.player
    if let duration = player.duration, seconds >= duration { return }
    // A video loaded early stands there, rounded to the player's timescale, and may have begun to play.
    if (seconds - 0.1 ... seconds + 1).contains(player.position) { return }
    jump?.cancel()
    jump = Task {
      player.pause()
      _ = await player.seek(to: seconds, tolerance: 0)
      guard !Task.isCancelled else { return }
      if !wentAway { player.play() }
    }
  }

  private func playFromStart() {
    jump?.cancel()
    let player = context.player
    jump = Task { _ = await player.seek(to: 0, tolerance: 0) }
  }
}
