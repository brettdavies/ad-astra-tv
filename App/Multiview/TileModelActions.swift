import AdAstraCore

extension TileModel {
  func soundPicture(canPlayFromStart: Bool) -> SoundPicture {
    switch phase {
    case .opening, .playing: video.isLive ? (isBehind ? .behind : .live) : .recording
    case .reconnecting: .reconnecting
    case .ended: .ended(canPlayFromStart: canPlayFromStart)
    case .cannotPlay: playback.address.isClosed(for: newestVideo()) ? .addressClosed : .cannotPlay
    }
  }

  func retry() {
    apply(playback.retry())
  }

  func watchLive() {
    jump(to: player.seekableRange.map(LiveEdge.target(in:)))
  }

  func watchFromStart() {
    jump(to: player.seekableRange.map(LiveEdge.start(of:)))
  }

  func playFromStart() {
    loadIfAwaited()
    jump(to: 0)
  }

  private func jump(to place: Double?) {
    guard let place else { return }
    let target = player
    Task {
      await move(target, to: place)
      target.play()
    }
  }

  func move(_ target: any PlayerControlling, to place: Double) async {
    isMoving = true
    seeksUnderWay += 1
    _ = await target.seek(to: place, tolerance: 0)
    seeksUnderWay -= 1
  }
}
