import AdAstraCore

extension TileModel {
  func setTogether(_ on: Bool) {
    isTogether = on
    if !on { fixedPoint = nil }
    keeper?.setPolicy(on ? .never : .after(seconds: Self.returnedPlaceDelay))
  }

  /// A mode plays the plain stream: a captioned one can't be dated from a fixed point.
  func loadFixed() {
    guard let fixedPoint, player.fixedPoint != fixedPoint, let url = video.streamURL else { return }
    awaitsLoad = false
    player.load(url, isLive: video.isLive, fixedPoint: fixedPoint)
  }

  /// Keeps the picture's still over it until it plays, so a video that loaded but is not lined up never shows.
  func holdStill() {
    isHeldByTogether = true
    guard !isHoldingStill else { return }
    isHoldingStill = true
    cover(true)
  }

  func liftHeldStill() {
    guard isHoldingStill else { return }
    isHoldingStill = false
    cover(false)
  }

  func releaseHold(startsOver: Bool) {
    isHeldByTogether = false
    guard !playback.isOver, !isLent else { return }
    loadIfAwaited()
    play(startsOver: startsOver)
  }

  func handOver() {
    apply(playback.handedOver())
  }

  func markStarted() {
    apply(playback.started())
  }

  func endAtItsEnd() {
    apply(playback.ended())
  }

  func revive() {
    playback.revive()
  }
}
