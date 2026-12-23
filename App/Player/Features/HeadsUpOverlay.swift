@MainActor
final class HeadsUpOverlay: PlayerFeature {
  var chrome: PlayerChrome { PlayerChrome() }

  init(context: any PlayerContext) {}

  func handle(_ signal: PlayerSignal) {}

  func close() {}
}
