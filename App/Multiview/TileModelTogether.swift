import AdAstraCore

extension TileModel {
  func setTogether(_ on: Bool) {
    isTogether = on
    player.waitsToMinimizeStalling = !on || isLent
    keeper?.setPolicy(on ? .never : .after(seconds: Self.returnedPlaceDelay))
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
