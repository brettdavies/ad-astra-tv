import AdAstraCore

extension TileModel {
  static let attemptLimit = 20

  func startAttempt() {
    if attempt != nil, attemptAge < Self.attemptLimit { return }
    cancelAttempt()
    attemptID += 1
    let id = attemptID
    attemptAge = 0
    attempt = Task { [weak self] in await self?.run(id) }
  }

  func cancelAttempt() {
    attempt?.cancel()
    attempt = nil
    candidate?.close()
    candidate = nil
  }

  func pauseForBackground() {
    wasPlayingBeforeBackground = player.wantsToPlay
    guard !playback.isLent else { return }
    player.pause()
    saveNow()
    cancelAttempt()
  }

  func resumeFromBackground(plays: Bool = true) {
    guard !playback.isOver, !playback.isLent else {
      wasPlayingBeforeBackground = false
      return
    }
    if playback.phase == .reconnecting { startAttempt() }
    guard wasPlayingBeforeBackground else { return }
    wasPlayingBeforeBackground = false
    guard plays else { return }
    player.play()
    guard video.isLive else { return }
    let live = player
    Task {
      if let end = live.seekableRange?.upperBound { _ = await live.seek(to: end, tolerance: 0) }
    }
  }

  func lend() {
    playback.lend()
    cancelAttempt()
  }

  func takeBack() {
    apply(playback.takeBack(isPlaying: player.state == .playing))
    spot = ResumeSpot(sampling: player, isLive: video.isLive)
    keeper?.setPolicy(isTogether ? .never : .after(seconds: Self.returnedPlaceDelay))
  }

  private func isCurrent(_ id: Int) -> Bool {
    id == attemptID && !isClosed && !Task.isCancelled && !playback.isOver && !playback.isLent
  }

  private func run(_ id: Int) async {
    defer { if id == attemptID { attempt = nil } }
    if isFirstTry, video.isLive {
      isFirstTry = false
      await services.catalog.refresh()
    }
    guard isCurrent(id) else { return }
    let newest = newestVideo()
    opened = newest
    if video.isLive, newest.state == .ended {
      apply(playback.catalogEnded(isStopped: true))
      return
    }
    guard let url = playback.address.url(for: newest) else {
      if playback.address.isClosed(for: newest) { apply(playback.addressClosed()) }
      return
    }
    let second = services.makePlayer()
    candidate = second
    let events = second.events()
    second.isMuted = true
    second.maximumHeight = player.maximumHeight
    second.forwardBuffer = player.forwardBuffer
    second.load(url, isLive: video.isLive)
    guard await isReady(events, on: newest), isCurrent(id) else { return discard(second) }
    await jump(second)
    guard isCurrent(id) else { return discard(second) }
    swapIn(second)
  }

  func newestVideo() -> Video {
    services.catalog.state.catalog?.videos.first { $0.id == video.id } ?? opened
  }

  private func isReady(_ events: AsyncStream<PlaybackEvent>, on video: Video) async -> Bool {
    for await event in events {
      switch event {
      case .ready:
        return true
      case let .failed(message):
        apply(playback.attemptFailed(on: video, closedByRedirect: message == StreamPlayer.redirectFailure))
        return false
      default:
        continue
      }
    }
    return false
  }

  private func jump(_ second: any PlayerControlling) async {
    if video.isLive {
      guard spot.wasBehind, let date = spot.date else { return }
      _ = await DateSeeker(player: second).jump(to: date)
    } else if spot.position > 0 {
      _ = await second.seek(to: spot.position, tolerance: 0)
    }
  }

  private func swapIn(_ second: any PlayerControlling) {
    second.isMuted = player.isMuted
    second.volume = player.volume
    candidate = nil
    adopt(second)
    report(self, .replaced)
    if isTogether { return }
    if spot.wantsToPlay { second.play() } else { apply(playback.started()) }
  }

  private func discard(_ second: any PlayerControlling) {
    second.close()
    if candidate === second { candidate = nil }
  }
}
