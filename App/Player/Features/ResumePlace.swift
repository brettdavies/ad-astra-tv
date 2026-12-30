import AdAstraCore

@MainActor
final class ResumePlace: PlayerFeature {
  private let context: any PlayerContext
  private let place: Double?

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

  func handle(_: PlayerSignal) {}

  func close() {}

  /// For each load of the video's address.
  func jumpToPlace() {
    guard let place else { return }
    if let length = context.video.durationSeconds, place >= Double(length) { return }
    let player = context.player
    context.holdPlaceSaves(true)
    Task { [weak self] in
      _ = await player.seek(to: place, tolerance: 0)
      // A failed player's jump can end after its replacement has started one.
      if let context = self?.context, context.player === player { context.holdPlaceSaves(false) }
    }
  }

  private func playFromStart() {
    let player = context.player
    Task { _ = await player.seek(to: 0, tolerance: 0) }
  }
}
