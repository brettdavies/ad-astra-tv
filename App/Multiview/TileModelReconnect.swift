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

  func noteStop() {
    if isMoving, seeksUnderWay == 0, player.state == .playing { isMoving = false }
    let stopped = isStopped
    guard stopped != wasStopped else { return }
    // A pause or a jump ends the wait, but the video is back only once it plays.
    guard stopped || phase != .playing || player.state == .playing else { return }
    wasStopped = stopped
    if playback.isSteady, phase == .playing, !playback.isLent { report(self, .stopped(stopped)) }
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
      if let end = live.seekableRange?.upperBound { await move(live, to: end) }
    }
  }

  func lend() {
    loadIfAwaited()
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
    guard let url = isTogether ? newest.streamURL : playback.address.url(for: newest) else {
      if playback.address.isClosed(for: newest) { apply(playback.addressClosed()) }
      return
    }
    let second = services.makePlayer()
    candidate = second
    let events = second.events()
    second.isMuted = true
    second.maximumHeight = player.maximumHeight
    second.forwardBuffer = player.forwardBuffer
    second.load(url, isLive: video.isLive, fixedPoint: isTogether ? fixedPoint : nil)
    let ready = await waitUntilReady(events) { closedByRedirect in
      apply(playback.attemptFailed(on: newest, closedByRedirect: closedByRedirect))
    }
    guard ready, isCurrent(id) else { return discard(second) }
    // In a mode the group moves the new player, so its old place is not restored.
    if !isTogether { await spot.restore(on: second, isLive: video.isLive) }
    guard isCurrent(id) else { return discard(second) }
    swapIn(second)
  }

  func newestVideo() -> Video {
    services.catalog.state.catalog?.videos.first { $0.id == video.id } ?? opened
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
