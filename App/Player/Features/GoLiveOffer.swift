@MainActor
final class GoLiveOffer: PlayerFeature {
  var chrome: PlayerChrome { PlayerChrome() }

  init(context: any PlayerContext) {}

  func handle(_ signal: PlayerSignal) {}

  func close() {}
}
