@MainActor
final class Reconnecting: PlayerFeature {
  var chrome: PlayerChrome { PlayerChrome() }

  init(context: any PlayerContext) {}

  func handle(_ signal: PlayerSignal) {}

  func close() {}
}
