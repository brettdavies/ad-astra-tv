import AdAstraCore

@MainActor
final class ResumePlace: PlayerFeature {
  private let context: any PlayerContext
  private let place: Double?
  /// The player that jumped, until its video's length is checked.
  private var unchecked: (any PlayerControlling)?
  private var wentAway = false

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

  /// True when an end reported now comes from a jump past it.
  var ownsTheEnd: Bool {
    unchecked === context.player && context.player.duration.map { $0 <= place ?? 0 } == true
  }

  func handle(_ signal: PlayerSignal) {
    switch signal {
    // The end of a jump past it can be reported before ready.
    case .playback(.ready), .playback(.ended): checkPlace()
    case .background: wentAway = true
    default: break
    }
  }

  func close() { unchecked = nil }

  /// For each load of the video's address.
  func jumpToPlace() {
    guard let place else { return }
    let player = context.player
    unchecked = player
    Task {
      guard unchecked === player else { return }
      _ = await player.seek(to: place, tolerance: 0)
    }
  }

  private func checkPlace() {
    guard ownsTheEnd else { return unchecked = nil }
    let player = context.player
    Task {
      _ = await player.seek(to: 0, tolerance: 0)
      unchecked = nil
      if !wentAway { player.play() }
    }
  }

  private func playFromStart() {
    let player = context.player
    Task { _ = await player.seek(to: 0, tolerance: 0) }
  }
}
