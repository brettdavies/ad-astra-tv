import AdAstraCore

extension TileModel {
  func setTogether(_ on: Bool) {
    isTogether = on
    player.waitsToMinimizeStalling = !on || isLent
    keeper?.setPolicy(on ? .never : .after(seconds: Self.returnedPlaceDelay))
  }

  /// Keeps the picture's still over it until it plays, so a video that loaded but is not lined up never shows.
  func holdStill() {
    isHeldByTogether = true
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
